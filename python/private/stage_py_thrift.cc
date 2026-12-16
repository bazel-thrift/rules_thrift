#include <dirent.h>
#include <errno.h>
#include <sys/stat.h>

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <string>
#include <unordered_map>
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
  std::string::size_type slash = dst.rfind('/');
  if (slash != std::string::npos && !MkdirP(dst.substr(0, slash))) {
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
      std::fprintf(stderr, "input tree %s is not a directory\n", tree_dir.c_str());
      ok_ = false;
      return false;
    }
    return Walk(tree_dir, "", owner);
  }

  bool ok() const { return ok_; }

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
              "%s and %s both generate %s. Give their .thrift files distinct Python namespaces.\n",
              std::min(prev.owner, owner).c_str(),
              std::max(prev.owner, owner).c_str(), rel.c_str());
          ok_ = false;
        } else if (!FilesEqual(prev.source_path, full)) {
          std::fprintf(
              stderr,
              "%s generates conflicting versions of %s from multiple .thrift files. "
              "Give them distinct Python namespaces.\n",
              owner.c_str(), rel.c_str());
          ok_ = false;
        }
        continue;
      }
      const std::string dst = output_dir_ + "/" + rel;
      if (!CopyFile(full, dst)) {
        ok_ = false;
      }
    }
    return ok_;
  }

  StageMode mode_;
  InitPolicy init_policy_;
  std::string output_dir_;
  bool ok_ = true;
  std::unordered_map<std::string, Origin> seen_;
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

}  // namespace

int main(int argc, char** argv) {
  if (argc != 5) {
    std::fprintf(
        stderr,
        "usage: %s <py|pyi|inline> <none|empty|all> <output_dir> <param_file>\n",
        argv[0]);
    return 2;
  }
  StageMode mode = StageMode::kPy;
  if (!ParseMode(argv[1], &mode)) {
    std::fprintf(stderr, "unknown mode %s (expected py, pyi, or inline)\n",
                 argv[1]);
    return 2;
  }
  InitPolicy init_policy = InitPolicy::kEmpty;
  if (!ParseInitPolicy(argv[2], &init_policy)) {
    std::fprintf(stderr,
                 "invalid init_file_policy %s (expected none, empty, or all)\n",
                 argv[2]);
    return 2;
  }
  const std::string output_dir = argv[3];
  if (!MkdirP(output_dir)) {
    return 1;
  }

  std::ifstream params(argv[4], std::ios::binary);
  if (!params) {
    std::fprintf(stderr, "failed to open parameter file %s\n", argv[4]);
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
                   argv[4], tree_dir.c_str());
      return 1;
    }
    stager.AddTree(tree_dir, owner);
  }
  return stager.ok() ? 0 : 1;
}
