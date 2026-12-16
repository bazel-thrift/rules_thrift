#include <dirent.h>
#include <errno.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <map>
#include <set>
#include <string>
#include <tuple>
#include <unordered_map>
#include <utility>
#include <vector>

namespace {

enum class StageMode {
  kPy,
  kPyi,
  kInline,
};

enum class InitPolicy {
  kNone,
  kEmpty,
  kAll,
};

struct Origin {
  std::string owner;
  std::string source_path;
};

bool EndsWith(const std::string& value, const std::string& suffix) {
  return value.size() >= suffix.size() &&
         value.compare(value.size() - suffix.size(), suffix.size(), suffix) == 0;
}

std::string Basename(const std::string& path) {
  std::string::size_type pos = path.rfind('/');
  return pos == std::string::npos ? path : path.substr(pos + 1);
}

bool ShouldInclude(StageMode mode, const std::string& rel_path) {
  const std::string base = Basename(rel_path);
  if (base == "py.typed") {
    return true;
  }
  switch (mode) {
    case StageMode::kPy:
      return EndsWith(rel_path, ".py");
    case StageMode::kPyi:
      return EndsWith(rel_path, ".pyi");
    case StageMode::kInline:
      return EndsWith(rel_path, ".py") || EndsWith(rel_path, ".pyi");
  }
  return false;
}

bool ShouldStripInit(InitPolicy policy, const std::string& name, off_t size) {
  if (name != "__init__.py" && name != "__init__.pyi") {
    return false;
  }
  switch (policy) {
    case InitPolicy::kNone:
      return false;
    case InitPolicy::kEmpty:
      return size == 0;
    case InitPolicy::kAll:
      return true;
  }
  return false;
}

bool MkdirP(const std::string& path) {
  if (path.empty() || path == ".") {
    return true;
  }
  std::string current;
  std::string::size_type start = 0;
  if (path[0] == '/') {
    current = "/";
    start = 1;
  }
  while (start <= path.size()) {
    std::string::size_type slash = path.find('/', start);
    std::string part = slash == std::string::npos
                           ? path.substr(start)
                           : path.substr(start, slash - start);
    if (!part.empty()) {
      if (!current.empty() && current[current.size() - 1] != '/') {
        current += '/';
      }
      current += part;
      if (mkdir(current.c_str(), 0755) != 0 && errno != EEXIST) {
        std::fprintf(stderr, "failed to create directory %s: %s\n",
                     current.c_str(), std::strerror(errno));
        return false;
      }
    }
    if (slash == std::string::npos) {
      break;
    }
    start = slash + 1;
  }
  return true;
}

void RmRf(const std::string& path) {
  struct stat st;
  if (lstat(path.c_str(), &st) != 0) {
    return;
  }
  if (S_ISDIR(st.st_mode)) {
    DIR* dir = opendir(path.c_str());
    if (dir) {
      std::vector<std::string> entries;
      while (struct dirent* entry = readdir(dir)) {
        const char* name = entry->d_name;
        if (std::strcmp(name, ".") == 0 || std::strcmp(name, "..") == 0) {
          continue;
        }
        entries.emplace_back(name);
      }
      closedir(dir);
      for (const std::string& name : entries) {
        RmRf(path + "/" + name);
      }
    }
    rmdir(path.c_str());
  } else {
    unlink(path.c_str());
  }
}

bool EnsureParentDir(const std::string& file_path) {
  std::string::size_type slash = file_path.rfind('/');
  if (slash == std::string::npos) {
    return true;
  }
  return MkdirP(file_path.substr(0, slash));
}

bool FilesEqual(const std::string& a, const std::string& b) {
  std::ifstream fa(a, std::ios::binary);
  std::ifstream fb(b, std::ios::binary);
  if (!fa || !fb) {
    return false;
  }
  char buf_a[8192];
  char buf_b[8192];
  while (true) {
    fa.read(buf_a, sizeof(buf_a));
    fb.read(buf_b, sizeof(buf_b));
    std::streamsize ca = fa.gcount();
    std::streamsize cb = fb.gcount();
    if (ca != cb || std::memcmp(buf_a, buf_b, static_cast<size_t>(ca)) != 0) {
      return false;
    }
    if (ca == 0) {
      return fa.eof() && fb.eof();
    }
  }
}

bool CopyFile(const std::string& src, const std::string& dst) {
  if (!EnsureParentDir(dst)) {
    return false;
  }
  std::ifstream in(src, std::ios::binary);
  if (!in) {
    std::fprintf(stderr, "failed to open input file %s\n", src.c_str());
    return false;
  }
  std::ofstream out(dst, std::ios::binary | std::ios::trunc);
  if (!out) {
    std::fprintf(stderr, "failed to open output file %s\n", dst.c_str());
    return false;
  }
  char buf[8192];
  while (in) {
    in.read(buf, sizeof(buf));
    std::streamsize count = in.gcount();
    if (count > 0) {
      out.write(buf, count);
      if (!out) {
        std::fprintf(stderr, "failed to write output file %s\n", dst.c_str());
        return false;
      }
    }
  }
  return in.eof() && out.good();
}

bool CopyTreeRecursive(const std::string& src_root, const std::string& rel_dir,
                       const std::string& dst_root) {
  const std::string full_dir =
      rel_dir.empty() ? src_root : src_root + "/" + rel_dir;
  DIR* dir = opendir(full_dir.c_str());
  if (!dir) {
    std::fprintf(stderr, "failed to open directory %s: %s\n", full_dir.c_str(),
                 std::strerror(errno));
    return false;
  }
  std::vector<std::string> entries;
  while (struct dirent* entry = readdir(dir)) {
    const char* name = entry->d_name;
    if (std::strcmp(name, ".") == 0 || std::strcmp(name, "..") == 0) {
      continue;
    }
    entries.emplace_back(name);
  }
  closedir(dir);
  std::sort(entries.begin(), entries.end());

  bool ok = true;
  for (const std::string& name : entries) {
    const std::string rel = rel_dir.empty() ? name : rel_dir + "/" + name;
    const std::string full = src_root + "/" + rel;
    struct stat st;
    if (stat(full.c_str(), &st) != 0) {
      std::fprintf(stderr, "failed to stat %s: %s\n", full.c_str(),
                   std::strerror(errno));
      ok = false;
      continue;
    }
    if (S_ISDIR(st.st_mode)) {
      if (!CopyTreeRecursive(src_root, rel, dst_root)) {
        ok = false;
      }
      continue;
    }
    if (!S_ISREG(st.st_mode)) {
      continue;
    }
    if (!CopyFile(full, dst_root + "/" + rel)) {
      ok = false;
    }
  }
  return ok;
}

bool RunSubprocess(const std::vector<std::string>& argv) {
  if (argv.empty()) {
    std::fprintf(stderr, "empty compiler command\n");
    return false;
  }
  std::vector<char*> c_argv;
  c_argv.reserve(argv.size() + 1);
  for (const std::string& arg : argv) {
    c_argv.push_back(const_cast<char*>(arg.c_str()));
  }
  c_argv.push_back(nullptr);

  pid_t pid = fork();
  if (pid < 0) {
    std::fprintf(stderr, "failed to fork compiler %s: %s\n", argv[0].c_str(),
                 std::strerror(errno));
    return false;
  }
  if (pid == 0) {
    execvp(c_argv[0], c_argv.data());
    std::fprintf(stderr, "failed to exec compiler %s: %s\n", argv[0].c_str(),
                 std::strerror(errno));
    _exit(127);
  }
  int status = 0;
  while (waitpid(pid, &status, 0) < 0) {
    if (errno == EINTR) {
      continue;
    }
    std::fprintf(stderr, "waitpid failed for %s: %s\n", argv[0].c_str(),
                 std::strerror(errno));
    return false;
  }
  if (WIFEXITED(status)) {
    return WEXITSTATUS(status) == 0;
  }
  if (WIFSIGNALED(status)) {
    std::fprintf(stderr, "compiler %s terminated by signal %d\n",
                 argv[0].c_str(), WTERMSIG(status));
  }
  return false;
}

class Stager {
 public:
  Stager(StageMode mode, InitPolicy init_policy, std::string output_dir)
      : mode_(mode),
        init_policy_(init_policy),
        output_dir_(std::move(output_dir)) {}

  bool AddTree(const std::string& tree_dir, const std::string& owner) {
    struct stat st;
    if (stat(tree_dir.c_str(), &st) != 0) {
      std::fprintf(stderr, "failed to stat input tree %s: %s\n",
                   tree_dir.c_str(), std::strerror(errno));
      ok_ = false;
      return false;
    }
    if (!S_ISDIR(st.st_mode)) {
      std::fprintf(stderr, "input tree %s is not a directory\n",
                   tree_dir.c_str());
      ok_ = false;
      return false;
    }
    return Walk(tree_dir, "", owner);
  }

  bool WriteManifest(const std::string& manifest_path) const {
    if (!EnsureParentDir(manifest_path)) {
      return false;
    }
    std::ofstream out(manifest_path, std::ios::binary | std::ios::trunc);
    if (!out) {
      std::fprintf(stderr, "failed to open manifest file %s\n",
                   manifest_path.c_str());
      return false;
    }
    for (const std::string& rel : manifest_entries_) {
      out << rel << '\n';
    }
    return out.good();
  }

  bool ok() const { return ok_; }
  size_t staged_py_count() const { return staged_py_count_; }
  size_t staged_pyi_count() const { return staged_pyi_count_; }

 private:
  bool Walk(const std::string& root, const std::string& rel_dir,
            const std::string& owner) {
    const std::string full_dir = rel_dir.empty() ? root : root + "/" + rel_dir;
    DIR* dir = opendir(full_dir.c_str());
    if (!dir) {
      std::fprintf(stderr, "failed to open directory %s: %s\n",
                   full_dir.c_str(), std::strerror(errno));
      ok_ = false;
      return false;
    }
    std::vector<std::string> entries;
    while (struct dirent* entry = readdir(dir)) {
      const char* name = entry->d_name;
      if (std::strcmp(name, ".") == 0 || std::strcmp(name, "..") == 0) {
        continue;
      }
      entries.emplace_back(name);
    }
    closedir(dir);
    std::sort(entries.begin(), entries.end());

    for (const std::string& name : entries) {
      const std::string rel = rel_dir.empty() ? name : rel_dir + "/" + name;
      const std::string full = root + "/" + rel;
      struct stat st;
      if (stat(full.c_str(), &st) != 0) {
        std::fprintf(stderr, "failed to stat %s: %s\n", full.c_str(),
                     std::strerror(errno));
        ok_ = false;
        continue;
      }
      if (S_ISDIR(st.st_mode)) {
        Walk(root, rel, owner);
        continue;
      }
      if (!S_ISREG(st.st_mode)) {
        continue;
      }
      if (!ShouldInclude(mode_, rel)) {
        continue;
      }
      if (ShouldStripInit(init_policy_, name, st.st_size)) {
        continue;
      }
      auto inserted = seen_.emplace(rel, Origin{owner, full});
      if (!inserted.second) {
        const Origin& prev = inserted.first->second;
        if (prev.owner != owner) {
          std::fprintf(
              stderr,
              "%s and %s both generate %s. Give their .thrift files distinct "
              "Python namespaces.\n",
              std::min(prev.owner, owner).c_str(),
              std::max(prev.owner, owner).c_str(), rel.c_str());
          ok_ = false;
        } else if (!FilesEqual(prev.source_path, full)) {
          std::fprintf(
              stderr,
              "%s generates conflicting versions of %s from multiple .thrift "
              "files. Give them distinct Python namespaces.\n",
              owner.c_str(), rel.c_str());
          ok_ = false;
        }
        continue;
      }
      const std::string dst = output_dir_ + "/" + rel;
      if (!CopyFile(full, dst)) {
        ok_ = false;
      } else {
        if (EndsWith(rel, ".py")) {
          staged_py_count_ += 1;
        } else if (EndsWith(rel, ".pyi")) {
          staged_pyi_count_ += 1;
        }
        if (name != "py.typed") {
          manifest_entries_.insert(rel);
        }
      }
    }
    return ok_;
  }

  StageMode mode_;
  InitPolicy init_policy_;
  std::string output_dir_;
  bool ok_ = true;
  size_t staged_py_count_ = 0;
  size_t staged_pyi_count_ = 0;
  std::unordered_map<std::string, Origin> seen_;
  std::set<std::string> manifest_entries_;
};

bool ParseMode(const char* raw, StageMode* mode) {
  if (std::strcmp(raw, "py") == 0) {
    *mode = StageMode::kPy;
    return true;
  }
  if (std::strcmp(raw, "pyi") == 0) {
    *mode = StageMode::kPyi;
    return true;
  }
  if (std::strcmp(raw, "inline") == 0) {
    *mode = StageMode::kInline;
    return true;
  }
  return false;
}

bool ParseInitPolicy(const char* raw, InitPolicy* policy) {
  if (std::strcmp(raw, "none") == 0) {
    *policy = InitPolicy::kNone;
    return true;
  }
  if (std::strcmp(raw, "empty") == 0) {
    *policy = InitPolicy::kEmpty;
    return true;
  }
  if (std::strcmp(raw, "all") == 0) {
    *policy = InitPolicy::kAll;
    return true;
  }
  return false;
}

std::string GeneratorName(const std::string& gen_spec) {
  std::string::size_type colon = gen_spec.find(':');
  return colon == std::string::npos ? gen_spec : gen_spec.substr(0, colon);
}

bool StageTreesToOutput(StageMode mode, InitPolicy init_policy,
                        const std::string& out_dir,
                        const std::string& manifest_path,
                        const std::vector<std::string>& trees,
                        const std::string& owner, size_t* py_count,
                        size_t* pyi_count) {
  if (!MkdirP(out_dir)) {
    return false;
  }
  Stager stager(mode, init_policy, out_dir);
  for (const std::string& tree : trees) {
    stager.AddTree(tree, owner);
  }
  if (!stager.ok()) {
    return false;
  }
  if (py_count) {
    *py_count = stager.staged_py_count();
  }
  if (pyi_count) {
    *pyi_count = stager.staged_pyi_count();
  }
  return stager.WriteManifest(manifest_path);
}

int RunStage(int argc, char** argv) {
  if (argc != 7) {
    std::fprintf(stderr,
                 "usage: %s stage <py|pyi|inline> <none|empty|all> "
                 "<output_dir> <manifest_file> <param_file>\n",
                 argv[0]);
    return 2;
  }
  StageMode mode = StageMode::kPy;
  if (!ParseMode(argv[2], &mode)) {
    std::fprintf(stderr, "unknown mode %s (expected py, pyi, or inline)\n",
                 argv[2]);
    return 2;
  }
  InitPolicy init_policy = InitPolicy::kAll;
  if (!ParseInitPolicy(argv[3], &init_policy)) {
    std::fprintf(stderr,
                 "invalid init_file_policy %s (expected none, empty, or all)\n",
                 argv[3]);
    return 2;
  }
  const std::string output_dir = argv[4];
  const std::string manifest_path = argv[5];
  if (!MkdirP(output_dir)) {
    return 1;
  }

  std::ifstream params(argv[6], std::ios::binary);
  if (!params) {
    std::fprintf(stderr, "failed to open parameter file %s\n", argv[6]);
    return 1;
  }

  Stager stager(mode, init_policy, output_dir);
  std::string tree_dir;
  while (std::getline(params, tree_dir)) {
    if (tree_dir.empty()) {
      continue;
    }
    std::string owner;
    if (!std::getline(params, owner)) {
      std::fprintf(stderr, "malformed parameter file %s: missing owner for %s\n",
                   argv[6], tree_dir.c_str());
      return 1;
    }
    stager.AddTree(tree_dir, owner);
  }
  if (!stager.ok()) {
    return 1;
  }
  return stager.WriteManifest(manifest_path) ? 0 : 1;
}

int RunCompileStage(int argc, char** argv) {
  if (argc != 3) {
    std::fprintf(stderr, "usage: %s compile-stage <param_file>\n", argv[0]);
    return 2;
  }
  std::ifstream params(argv[2], std::ios::binary);
  if (!params) {
    std::fprintf(stderr, "failed to open parameter file %s\n", argv[2]);
    return 1;
  }

  enum class Section {
    kNone,
    kCompilerFlags,
    kIncludeRoots,
    kSources,
  };
  Section section = Section::kNone;
  std::string compiler;
  std::string owner;
  InitPolicy init_policy = InitPolicy::kAll;
  std::string py_gen;
  std::string pyi_gen;
  std::string py_out_dir;
  std::string py_manifest;
  std::string pyi_out_dir;
  std::string pyi_manifest;
  std::string inline_out_dir;
  std::string inline_manifest;
  std::vector<std::string> compiler_flags;
  std::vector<std::string> include_roots;
  std::vector<std::string> sources;

  std::string line;
  while (std::getline(params, line)) {
    if (line.empty()) {
      continue;
    }
    if (line == "--compiler") {
      if (!std::getline(params, compiler)) {
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--owner") {
      if (!std::getline(params, owner)) {
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--init-policy") {
      std::string raw;
      if (!std::getline(params, raw) || !ParseInitPolicy(raw.c_str(), &init_policy)) {
        std::fprintf(stderr, "invalid --init-policy %s\n", raw.c_str());
        return 2;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--py-gen") {
      if (!std::getline(params, py_gen)) {
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--pyi-gen") {
      if (!std::getline(params, pyi_gen)) {
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--py-out") {
      if (!std::getline(params, py_out_dir) || !std::getline(params, py_manifest)) {
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--pyi-out") {
      if (!std::getline(params, pyi_out_dir) || !std::getline(params, pyi_manifest)) {
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--inline-out") {
      if (!std::getline(params, inline_out_dir) ||
          !std::getline(params, inline_manifest)) {
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--compiler-flags") {
      section = Section::kCompilerFlags;
      continue;
    }
    if (line == "--include-roots") {
      section = Section::kIncludeRoots;
      continue;
    }
    if (line == "--sources") {
      section = Section::kSources;
      continue;
    }
    if (section == Section::kCompilerFlags) {
      compiler_flags.push_back(line);
    } else if (section == Section::kIncludeRoots) {
      include_roots.push_back(line);
    } else if (section == Section::kSources) {
      sources.push_back(line);
    }
  }

  if (compiler.empty()) {
    std::fprintf(stderr, "compile-stage requires --compiler\n");
    return 2;
  }

  const char* tmp_env = std::getenv("TMPDIR");
  std::string tmp_base = (tmp_env && tmp_env[0] != '\0') ? tmp_env : "/tmp";
  while (tmp_base.size() > 1 && tmp_base[tmp_base.size() - 1] == '/') {
    tmp_base.pop_back();
  }
  std::string tmpl = tmp_base + "/rules_thrift_py_XXXXXX";
  std::vector<char> tmpl_buf(tmpl.begin(), tmpl.end());
  tmpl_buf.push_back('\0');
  char* tmp_c = mkdtemp(tmpl_buf.data());
  if (!tmp_c) {
    std::fprintf(stderr, "failed to create temp directory under %s: %s\n",
                 tmp_base.c_str(), std::strerror(errno));
    return 1;
  }
  const std::string tmp_root(tmp_c);

  std::vector<std::string> py_trees;
  std::vector<std::string> pyi_trees;
  bool ok = true;

  auto InvokeGen = [&](const std::string& gen_spec, const std::string& prefix,
                       std::vector<std::string>* trees) {
    for (size_t i = 0; i < sources.size(); ++i) {
      std::string out_dir =
          tmp_root + "/" + prefix + "_" + std::to_string(i);
      if (!MkdirP(out_dir)) {
        ok = false;
        return;
      }
      std::vector<std::string> cmd;
      cmd.push_back(compiler);
      for (const std::string& flag : compiler_flags) {
        cmd.push_back(flag);
      }
      cmd.push_back("--gen");
      cmd.push_back(gen_spec);
      for (const std::string& root : include_roots) {
        cmd.push_back("-I");
        cmd.push_back(root);
      }
      cmd.push_back("-out");
      cmd.push_back(out_dir);
      cmd.push_back(sources[i]);
      if (!RunSubprocess(cmd)) {
        ok = false;
        return;
      }
      trees->push_back(out_dir);
    }
  };

  if (ok && !py_gen.empty()) {
    InvokeGen(py_gen, "py", &py_trees);
  }
  if (ok && !pyi_gen.empty()) {
    InvokeGen(pyi_gen, "pyi", &pyi_trees);
  }

  if (ok && !py_out_dir.empty()) {
    size_t py_count = 0;
    if (!StageTreesToOutput(StageMode::kPy, init_policy, py_out_dir,
                            py_manifest, py_trees, owner, &py_count, nullptr)) {
      ok = false;
    } else if (!sources.empty() && !py_gen.empty() && py_count == 0) {
      std::fprintf(
          stderr,
          "ThriftPyGen produced no .py files for %s; does the compiler support "
          "generator '%s'?\n",
          owner.c_str(), GeneratorName(py_gen).c_str());
      ok = false;
    }
  }
  if (ok && !pyi_out_dir.empty()) {
    const std::vector<std::string>& stub_inputs =
        !pyi_gen.empty() ? pyi_trees : py_trees;
    size_t pyi_count = 0;
    if (!StageTreesToOutput(StageMode::kPyi, init_policy, pyi_out_dir,
                            pyi_manifest, stub_inputs, owner, nullptr,
                            &pyi_count)) {
      ok = false;
    } else if (!sources.empty() && !pyi_gen.empty() && pyi_count == 0) {
      std::fprintf(
          stderr,
          "ThriftPyiGen produced no .pyi files for %s; does the compiler "
          "support generator '%s'?\n",
          owner.c_str(), GeneratorName(pyi_gen).c_str());
      ok = false;
    }
  }
  if (ok && !inline_out_dir.empty()) {
    std::vector<std::string> combined = py_trees;
    combined.insert(combined.end(), pyi_trees.begin(), pyi_trees.end());
    size_t py_count = 0;
    size_t pyi_count = 0;
    if (!StageTreesToOutput(StageMode::kInline, init_policy, inline_out_dir,
                            inline_manifest, combined, owner, &py_count,
                            &pyi_count)) {
      ok = false;
    } else {
      if (!sources.empty() && !py_gen.empty() && py_count == 0) {
        std::fprintf(
            stderr,
            "ThriftPyInlineGen produced no .py files for %s; does the compiler "
            "support generator '%s'?\n",
            owner.c_str(), GeneratorName(py_gen).c_str());
        ok = false;
      }
      if (!sources.empty() && !pyi_gen.empty() && pyi_count == 0) {
        std::fprintf(
            stderr,
            "ThriftPyInlineGen produced no .pyi files for %s; does the "
            "compiler support generator '%s'?\n",
            owner.c_str(), GeneratorName(pyi_gen).c_str());
        ok = false;
      }
    }
  }

  RmRf(tmp_root);
  return ok ? 0 : 1;
}

int RunCopy(int argc, char** argv) {
  if (argc != 4) {
    std::fprintf(stderr, "usage: %s copy <src_dir> <dst_dir>\n", argv[0]);
    return 2;
  }
  const std::string src_dir = argv[2];
  const std::string dst_dir = argv[3];
  struct stat st;
  if (stat(src_dir.c_str(), &st) != 0 || !S_ISDIR(st.st_mode)) {
    std::fprintf(stderr, "input tree %s is not a directory\n", src_dir.c_str());
    return 1;
  }
  if (!MkdirP(dst_dir)) {
    return 1;
  }
  return CopyTreeRecursive(src_dir, "", dst_dir) ? 0 : 1;
}

int RunValidate(int argc, char** argv) {
  if (argc != 4) {
    std::fprintf(stderr, "usage: %s validate <output_closure> <param_file>\n",
                 argv[0]);
    return 2;
  }
  const std::string output_closure = argv[2];
  std::ifstream params(argv[3], std::ios::binary);
  if (!params) {
    std::fprintf(stderr, "failed to open parameter file %s\n", argv[3]);
    return 1;
  }

  enum class Section {
    kNone,
    kRequired,
    kProvided,
    kManifests,
    kClosures,
  };
  Section section = Section::kNone;
  std::string subject;
  std::set<std::string> required;
  std::set<std::string> provided;
  std::set<std::pair<std::string, std::string>> manifest_pairs;
  std::set<std::string> closure_files;

  std::string line;
  while (std::getline(params, line)) {
    if (line.empty()) {
      continue;
    }
    if (line == "--subject") {
      if (!std::getline(params, subject)) {
        std::fprintf(stderr, "malformed parameter file %s: missing --subject\n",
                     argv[3]);
        return 1;
      }
      section = Section::kNone;
      continue;
    }
    if (line == "--required") {
      section = Section::kRequired;
      continue;
    }
    if (line == "--provided") {
      section = Section::kProvided;
      continue;
    }
    if (line == "--manifests") {
      section = Section::kManifests;
      continue;
    }
    if (line == "--closures") {
      section = Section::kClosures;
      continue;
    }
    if (section == Section::kRequired) {
      required.insert(line);
    } else if (section == Section::kProvided) {
      provided.insert(line);
    } else if (section == Section::kManifests) {
      std::string owner;
      if (!std::getline(params, owner)) {
        std::fprintf(stderr,
                     "malformed parameter file %s: missing owner for %s\n",
                     argv[3], line.c_str());
        return 1;
      }
      manifest_pairs.insert(std::make_pair(line, owner));
    } else if (section == Section::kClosures) {
      closure_files.insert(line);
    }
  }

  bool ok = true;
  std::map<std::string, std::string> module_owner;
  std::set<std::tuple<std::string, std::string, std::string>> collisions;
  struct SealedEntry {
    std::string pkg_prefix;
    std::string owner;
    std::string rel;
  };
  std::map<std::string, std::vector<SealedEntry>> sealed_by_ext;
  std::map<std::string, std::map<std::string, std::map<std::string, std::string>>>
      dir_children_by_ext;

  auto RecordModule = [&](const std::string& rel, const std::string& owner) {
    auto inserted = module_owner.emplace(rel, owner);
    if (!inserted.second) {
      if (inserted.first->second != owner) {
        const std::string& prev = inserted.first->second;
        collisions.insert(
            std::make_tuple(std::min(prev, owner), std::max(prev, owner), rel));
      }
      return;
    }
    std::string ext;
    if (EndsWith(rel, ".py")) {
      ext = ".py";
    } else if (EndsWith(rel, ".pyi")) {
      ext = ".pyi";
    } else {
      return;
    }

    auto& dir_children = dir_children_by_ext[ext];
    std::string::size_type pos = 0;
    while ((pos = rel.find('/', pos)) != std::string::npos) {
      std::string prefix = rel.substr(0, pos);
      auto& owners = dir_children[prefix];
      auto it = owners.find(owner);
      if (it != owners.end()) {
        if (rel < it->second) {
          it->second = rel;
        }
      } else if (owners.size() < 2) {
        owners.emplace(owner, rel);
      }
      pos += 1;
    }

    const std::string init_suffix = "/__init__" + ext;
    const std::string bare_init = "__init__" + ext;
    if (EndsWith(rel, init_suffix)) {
      std::string prefix = rel.substr(0, rel.size() - init_suffix.size());
      if (!prefix.empty()) {
        sealed_by_ext[ext].push_back(SealedEntry{prefix, owner, rel});
      }
    } else if (rel != bare_init) {
      std::string prefix = rel.substr(0, rel.size() - ext.size());
      if (!prefix.empty()) {
        sealed_by_ext[ext].push_back(SealedEntry{prefix, owner, rel});
      }
    }
  };

  for (const std::string& closure_path : closure_files) {
    std::ifstream in(closure_path, std::ios::binary);
    if (!in) {
      std::fprintf(stderr, "failed to open closure file %s\n",
                   closure_path.c_str());
      ok = false;
      continue;
    }
    std::string entry;
    while (std::getline(in, entry)) {
      if (entry.empty()) {
        continue;
      }
      if (entry.compare(0, 5, "node ") == 0) {
        provided.insert(entry.substr(5));
      } else if (entry.compare(0, 4, "mod ") == 0) {
        std::string payload = entry.substr(4);
        std::string::size_type tab = payload.find('\t');
        if (tab == std::string::npos) {
          std::fprintf(stderr, "malformed closure entry in %s: %s\n",
                       closure_path.c_str(), entry.c_str());
          ok = false;
          continue;
        }
        RecordModule(payload.substr(0, tab), payload.substr(tab + 1));
      } else {
        std::fprintf(stderr, "unknown closure entry in %s: %s\n",
                     closure_path.c_str(), entry.c_str());
        ok = false;
      }
    }
  }

  for (const auto& pair : manifest_pairs) {
    const std::string& manifest_path = pair.first;
    const std::string& owner = pair.second;
    std::ifstream in(manifest_path, std::ios::binary);
    if (!in) {
      std::fprintf(stderr, "failed to open manifest file %s\n",
                   manifest_path.c_str());
      ok = false;
      continue;
    }
    std::string rel;
    while (std::getline(in, rel)) {
      if (rel.empty()) {
        continue;
      }
      RecordModule(rel, owner);
    }
  }

  for (const std::string& req : required) {
    if (provided.find(req) == provided.end()) {
      if (!subject.empty()) {
        std::fprintf(stderr,
                     "%s requires a py_thrift_library covering %s in deps.\n",
                     subject.c_str(), req.c_str());
      } else {
        std::fprintf(stderr,
                     "missing py_thrift_library covering %s in deps.\n",
                     req.c_str());
      }
      ok = false;
    }
  }

  for (const auto& c : collisions) {
    std::fprintf(
        stderr,
        "%s and %s both generate %s. Give their .thrift files distinct Python "
        "namespaces.\n",
        std::get<0>(c).c_str(), std::get<1>(c).c_str(), std::get<2>(c).c_str());
    ok = false;
  }

  std::set<std::tuple<std::string, std::string, std::string, std::string, std::string>>
      shadows;
  for (const auto& ext_pair : sealed_by_ext) {
    const auto dir_it = dir_children_by_ext.find(ext_pair.first);
    if (dir_it == dir_children_by_ext.end()) {
      continue;
    }
    for (const SealedEntry& entry : ext_pair.second) {
      const auto children_it = dir_it->second.find(entry.pkg_prefix);
      if (children_it == dir_it->second.end()) {
        continue;
      }
      for (const auto& child : children_it->second) {
        if (child.first != entry.owner) {
          shadows.insert(std::make_tuple(entry.owner, entry.rel, child.first,
                                         child.second, entry.pkg_prefix));
        }
      }
    }
  }
  for (const auto& s : shadows) {
    std::fprintf(
        stderr,
        "%s generates %s which shadows %s (%s) under %s/. Give their .thrift "
        "files distinct Python namespaces or use init_file_policy = \"all\".\n",
        std::get<0>(s).c_str(), std::get<1>(s).c_str(), std::get<2>(s).c_str(),
        std::get<3>(s).c_str(), std::get<4>(s).c_str());
    ok = false;
  }

  if (!ok) {
    return 1;
  }
  if (!EnsureParentDir(output_closure)) {
    return 1;
  }
  std::ofstream out(output_closure, std::ios::binary | std::ios::trunc);
  if (!out) {
    std::fprintf(stderr, "failed to write closure file %s\n",
                 output_closure.c_str());
    return 1;
  }
  for (const std::string& node : provided) {
    out << "node " << node << '\n';
  }
  for (const auto& entry : module_owner) {
    out << "mod " << entry.first << '\t' << entry.second << '\n';
  }
  return out.good() ? 0 : 1;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 2) {
    std::fprintf(stderr, "usage: %s <stage|compile-stage|copy|validate> ...\n",
                 argv[0]);
    return 2;
  }
  if (std::strcmp(argv[1], "stage") == 0) {
    return RunStage(argc, argv);
  }
  if (std::strcmp(argv[1], "compile-stage") == 0) {
    return RunCompileStage(argc, argv);
  }
  if (std::strcmp(argv[1], "copy") == 0) {
    return RunCopy(argc, argv);
  }
  if (std::strcmp(argv[1], "validate") == 0) {
    return RunValidate(argc, argv);
  }
  std::fprintf(stderr,
               "unknown subcommand %s (expected stage, compile-stage, copy, or "
               "validate)\n",
               argv[1]);
  return 2;
}
