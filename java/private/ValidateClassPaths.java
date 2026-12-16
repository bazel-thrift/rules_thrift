package rules_thrift.java;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.stream.Stream;

/**
 * Fails when two thrift libraries generate the same Java file, which would put two classes with
 * one name on the classpath.
 *
 * <p>Usage: {@code ValidateClassPaths <output> <param file>}. The parameter file has one argument
 * per line: the label of the library that owns the trees, {@code --trees}, the generated
 * directories of that library, {@code --manifests}, and the outputs of earlier runs for other
 * libraries. The output lists each file of the trees as its path, a tab and the owner.
 */
public final class ValidateClassPaths {
  private final Map<String, String> owners = new HashMap<>();
  private final Map<String, String> ownFiles = new TreeMap<>();
  private boolean ok = true;

  private void add(String path, String owner, boolean own) {
    String previous = owners.putIfAbsent(path, owner);
    if (previous == null) {
      if (own) {
        ownFiles.put(path, owner);
      }
      return;
    }
    if (previous.equals(owner) && !own) {
      return;
    }
    ok = false;
    if (previous.equals(owner)) {
      System.err.printf(
          "two .thrift files of %s both generate %s. Give them different `namespace java` or type names.%n",
          owner, path);
    } else {
      String first = previous.compareTo(owner) < 0 ? previous : owner;
      String second = previous.compareTo(owner) < 0 ? owner : previous;
      System.err.printf(
          "%s and %s both generate %s, so the classpath has two classes with one name and the first"
              + " one wins. Give their .thrift files different `namespace java` or type names.%n",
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
      add(file, owner, true);
    }
  }

  private void addManifest(Path manifest) throws IOException {
    for (String line : Files.readAllLines(manifest, StandardCharsets.UTF_8)) {
      int tab = line.indexOf('\t');
      if (tab < 0) {
        throw new IOException(manifest + " has a line without a tab: " + line);
      }
      add(line.substring(0, tab), line.substring(tab + 1), false);
    }
  }

  public static void main(String[] args) throws IOException {
    if (args.length != 2) {
      System.err.println("usage: ValidateClassPaths <output> <param file>");
      System.exit(2);
    }
    List<String> params = Files.readAllLines(Paths.get(args[1]), StandardCharsets.UTF_8);
    int trees = params.indexOf("--trees");
    int manifests = params.indexOf("--manifests");
    if (trees != 1 || manifests < trees) {
      System.err.println(args[1] + " is not a parameter file of an owner, --trees and --manifests");
      System.exit(2);
    }
    String owner = params.get(0);
    ValidateClassPaths validator = new ValidateClassPaths();
    for (String manifest : params.subList(manifests + 1, params.size())) {
      validator.addManifest(Paths.get(manifest));
    }
    for (String tree : params.subList(trees + 1, manifests)) {
      validator.addTree(Paths.get(tree), owner);
    }
    if (!validator.ok) {
      System.exit(1);
    }
    StringBuilder output = new StringBuilder();
    validator.ownFiles.forEach((path, fileOwner) -> output.append(path).append('\t').append(fileOwner).append('\n'));
    Files.write(Paths.get(args[0]), output.toString().getBytes(StandardCharsets.UTF_8));
  }
}
