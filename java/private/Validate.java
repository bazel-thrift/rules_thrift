package rules_thrift.java;

import java.io.FileDescriptor;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.stream.Stream;

/**
 * Checks the closure of one thrift library before its Java reaches a classpath: that no include
 * path names two .thrift files, and that no two libraries generate the same Java file.
 *
 * <p>Usage: {@code Validate <output> <param file>}. The parameter file has one argument per line:
 * the label of the library, its include roots ({@code .} for the repository root), {@code
 * --sources}, a path and an owner label for each .thrift file of the closure, {@code --trees}, the
 * generated directories of the library, {@code --closures}, and the outputs of the runs for its
 * direct deps. The output lists each Java file of the trees and of those outputs as its path, a
 * tab and the label of the library that generates it, so it covers the whole closure.
 */
public final class Validate {
  private static final PrintStream ERR =
      new PrintStream(new FileOutputStream(FileDescriptor.err), true, StandardCharsets.UTF_8);

  private final Set<String> roots = new HashSet<>();
  private boolean hasRepositoryRoot;
  private final Map<String, String[]> includes = new HashMap<>();
  private final Map<String, String> classOwners = new TreeMap<>();
  private boolean ok = true;

  private void addRoot(String root) {
    if (root.equals(".")) {
      hasRepositoryRoot = true;
    } else {
      roots.add(root);
    }
  }

  private void addSource(String source, String owner) {
    if (hasRepositoryRoot) {
      checkInclude(source, source, owner);
    }
    for (int slash = source.lastIndexOf('/'); slash > 0; slash = source.lastIndexOf('/', slash - 1)) {
      if (roots.contains(source.substring(0, slash))) {
        checkInclude(source.substring(slash + 1), source, owner);
      }
    }
  }

  private void checkInclude(String includePath, String source, String owner) {
    String[] previous = includes.putIfAbsent(includePath, new String[] {source, owner});
    if (previous == null || previous[0].equals(source)) {
      return;
    }
    ok = false;
    ERR.printf(
        "include path %s names %s of %s and %s of %s, under two include roots. thrift uses the"
            + " first -I that has it, so give the files different paths under their include"
            + " roots.%n",
        includePath, previous[0], previous[1], source, owner);
  }

  private void addClass(String path, String owner, boolean own) {
    String previous = classOwners.putIfAbsent(path, owner);
    if (previous == null || (previous.equals(owner) && !own)) {
      return;
    }
    ok = false;
    if (previous.equals(owner)) {
      ERR.printf(
          "two .thrift files of %s both generate %s. Give them different `namespace java` or type"
              + " names.%n",
          owner, path);
    } else {
      String first = previous.compareTo(owner) < 0 ? previous : owner;
      String second = previous.compareTo(owner) < 0 ? owner : previous;
      ERR.printf(
          "%s and %s both generate %s, so the classpath has two classes with one name and the"
              + " first one wins. Give their .thrift files different `namespace java` or type"
              + " names.%n",
          first, second, path);
    }
  }

  private void addTree(Path tree, String owner) throws IOException {
    List<String> files = new ArrayList<>();
    try (Stream<Path> walk = Files.walk(tree)) {
      walk.filter(Files::isRegularFile)
          .forEach(file -> files.add(tree.relativize(file).toString().replace('\\', '/')));
    }
    for (String file : files) {
      addClass(file, owner, true);
    }
  }

  private void addClosure(Path closure) throws IOException {
    for (String line : Files.readAllLines(closure, StandardCharsets.UTF_8)) {
      int tab = line.indexOf('\t');
      if (tab < 0) {
        throw new IOException(closure + " has a line without a tab: " + line);
      }
      addClass(line.substring(0, tab), line.substring(tab + 1), false);
    }
  }

  public static void main(String[] args) throws IOException {
    if (args.length != 2) {
      ERR.println("usage: Validate <output> <param file>");
      System.exit(2);
    }
    List<String> params = Files.readAllLines(Paths.get(args[1]), StandardCharsets.UTF_8);
    int sources = params.indexOf("--sources");
    int trees = params.indexOf("--trees");
    int closures = params.indexOf("--closures");
    if (sources < 1 || trees < sources || closures < trees || (trees - sources) % 2 == 0) {
      ERR.println(
          args[1]
              + " is not a parameter file of an owner, include roots, --sources and source and"
              + " owner pairs, --trees and --closures");
      System.exit(2);
    }
    String owner = params.get(0);
    Validate validator = new Validate();
    for (String root : params.subList(1, sources)) {
      validator.addRoot(root);
    }
    for (int i = sources + 1; i < trees; i += 2) {
      validator.addSource(params.get(i), params.get(i + 1));
    }
    for (String closure : params.subList(closures + 1, params.size())) {
      validator.addClosure(Paths.get(closure));
    }
    for (String tree : params.subList(trees + 1, closures)) {
      validator.addTree(Paths.get(tree), owner);
    }
    if (!validator.ok) {
      System.exit(1);
    }
    StringBuilder output = new StringBuilder();
    validator.classOwners.forEach(
        (path, classOwner) -> output.append(path).append('\t').append(classOwner).append('\n'));
    Files.write(Paths.get(args[0]), output.toString().getBytes(StandardCharsets.UTF_8));
  }
}
