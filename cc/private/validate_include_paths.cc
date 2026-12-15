#include <algorithm>
#include <cstdio>
#include <fstream>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <utility>

namespace {

struct Origin {
  std::string source;
  std::string owner;
};

class IncludePathChecker {
 public:
  void AddRoot(const std::string& root) {
    if (root == ".") {
      has_repository_root_ = true;
    } else {
      roots_.insert(root);
    }
  }

  void AddSource(const std::string& source, const std::string& owner) {
    if (has_repository_root_) {
      Check(source, source, owner);
    }
    std::string::size_type slash = source.size();
    while ((slash = source.rfind('/', slash - 1)) != std::string::npos) {
      if (roots_.count(source.substr(0, slash)) != 0) {
        Check(source.substr(slash + 1), source, owner);
      }
      if (slash == 0) {
        break;
      }
    }
  }

  void AddHeader(const std::string& stem, const std::string& owner) {
    auto inserted = header_owners_.emplace(stem, owner);
    const std::string& first = inserted.first->second;
    if (inserted.second || first == owner) {
      return;
    }
    std::fprintf(stderr,
                 "%s and %s both generate the C++ headers %s_*.h, so an include of one can resolve to the other. "
                 "Give their .thrift files different paths under their include roots.\n",
                 std::min(first, owner).c_str(), std::max(first, owner).c_str(), stem.c_str());
    ok_ = false;
  }

  bool ok() const { return ok_; }

 private:
  void Check(const std::string& include_path, const std::string& source, const std::string& owner) {
    auto inserted = seen_.emplace(include_path, Origin{source, owner});
    const Origin& previous = inserted.first->second;
    if (inserted.second || previous.source == source) {
      return;
    }
    std::fprintf(stderr,
                 "include path %s names %s of %s and %s of %s, under two include roots. thrift uses the first -I "
                 "that has it, so give the files different paths under their include roots.\n",
                 include_path.c_str(), previous.source.c_str(), previous.owner.c_str(), source.c_str(),
                 owner.c_str());
    ok_ = false;
  }

  bool has_repository_root_ = false;
  bool ok_ = true;
  std::unordered_set<std::string> roots_;
  std::unordered_map<std::string, Origin> seen_;
  std::unordered_map<std::string, std::string> header_owners_;
};

bool ReadParamFile(const char* path, IncludePathChecker& checker) {
  std::ifstream params(path, std::ios::binary);
  if (!params) {
    return false;
  }
  std::string line;
  bool in_sources = false;
  bool in_headers = false;
  while (std::getline(params, line)) {
    if (in_sources && !in_headers && line == "--headers") {
      in_headers = true;
      continue;
    }
    if (!in_sources) {
      if (line == "--sources") {
        in_sources = true;
      } else {
        checker.AddRoot(line);
      }
      continue;
    }
    std::string owner;
    if (!std::getline(params, owner)) {
      return false;
    }
    if (in_headers) {
      checker.AddHeader(line, owner);
    } else {
      checker.AddSource(line, owner);
    }
  }
  return in_sources;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc != 3) {
    std::fprintf(stderr, "usage: %s <output> <param file>\n", argv[0]);
    return 2;
  }
  IncludePathChecker checker;
  if (!ReadParamFile(argv[2], checker)) {
    std::fprintf(stderr, "%s is not a parameter file of include roots, --sources and source and owner pairs, and --headers and header and owner pairs\n", argv[2]);
    return 1;
  }
  if (!checker.ok()) {
    return 1;
  }
  std::ofstream output(argv[1], std::ios::binary | std::ios::trunc);
  return output ? 0 : 1;
}
