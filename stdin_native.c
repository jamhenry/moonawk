#include "moonbit.h"
#include <stdint.h>

#ifdef _WIN32
#include <io.h>
#include <fcntl.h>

MOONBIT_FFI_EXPORT int32_t moonawk_read_stdin(uint8_t *buf, int32_t len) {
  static int binary = 0;
  if (!binary) {
    _setmode(0, _O_BINARY);
    binary = 1;
  }
  int n = _read(0, buf, (unsigned)len);
  return n < 0 ? -1 : (int32_t)n;
}

#else
#include <unistd.h>
#include <errno.h>

// x/fs reads files with pread(), which fails with ESPIPE on pipes;
// stdin therefore needs its own sequential read(2).
MOONBIT_FFI_EXPORT int32_t moonawk_read_stdin(uint8_t *buf, int32_t len) {
  ssize_t n;
  do {
    n = read(0, buf, (size_t)len);
  } while (n < 0 && errno == EINTR);
  return n < 0 ? -1 : (int32_t)n;
}

#endif
