#include <zlib.h>

#include <cstring>
#include <string_view>
#include <vector>

auto main() -> int
{
  // The headers of the `dev` output match the library of the `out` output.
  if (std::strcmp(zlibVersion(), ZLIB_VERSION) != 0) {
    return 1;
  }

  constexpr auto input = std::string_view{"Hello, world!"};

  auto compressed = std::vector<Bytef>(compressBound(input.size()));
  auto compressed_size = static_cast<uLongf>(compressed.size());
  if (compress(
          compressed.data(),
          &compressed_size,
          reinterpret_cast<const Bytef*>(input.data()),
          input.size()
      ) != Z_OK) {
    return 1;
  }

  auto output = std::vector<char>(input.size());
  auto output_size = static_cast<uLongf>(output.size());
  if (uncompress(
          reinterpret_cast<Bytef*>(output.data()),
          &output_size,
          compressed.data(),
          compressed_size
      ) != Z_OK) {
    return 1;
  }

  return std::string_view{output.data(), output_size} == input ? 0 : 1;
}
