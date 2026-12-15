#include <fstream>

int main(int argc, char** argv) {
  if (argc != 3) {
    return 2;
  }
  std::ofstream output(argv[1]);
  output << "permissive\n";
  return output ? 0 : 1;
}
