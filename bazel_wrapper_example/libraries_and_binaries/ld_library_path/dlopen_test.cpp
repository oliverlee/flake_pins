#include <dlfcn.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>

auto main() -> int
{
  // For a file name without a slash, `dlopen` searches the directories of
  // `LD_LIBRARY_PATH`, among others.
  auto* const handle = ::dlopen("libbrotlidec.so.1", RTLD_NOW);
  if (handle == nullptr) {
    std::fprintf(stderr, "%s\n", ::dlerror());
    return EXIT_FAILURE;
  }

  using version_function = auto() -> std::uint32_t;
  auto* const version = reinterpret_cast<version_function*>(
      ::dlsym(handle, "BrotliDecoderVersion"));
  if (version == nullptr) {
    std::fprintf(stderr, "%s\n", ::dlerror());
    return EXIT_FAILURE;
  }

  // Calling a function of the library shows that it loaded.
  std::printf("brotli %#x\n", version());
  return EXIT_SUCCESS;
}
