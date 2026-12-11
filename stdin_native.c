#include "moonbit.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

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

#define moonawk_popen _popen
#define moonawk_pclose _pclose

#else
#include <unistd.h>
#include <errno.h>
#include <sys/wait.h>

// x/fs reads files with pread(), which fails with ESPIPE on pipes;
// stdin therefore needs its own sequential read(2).
MOONBIT_FFI_EXPORT int32_t moonawk_read_stdin(uint8_t *buf, int32_t len) {
  ssize_t n;
  do {
    n = read(0, buf, (size_t)len);
  } while (n < 0 && errno == EINTR);
  return n < 0 ? -1 : (int32_t)n;
}

#define moonawk_popen popen
#define moonawk_pclose pclose

#endif

// AWK output is raw bytes on stdout; returning -1 on a C-level write error
// lets the interpreter report a broken pipe as a write error, like awk's
// "write error on stdout".
MOONBIT_FFI_EXPORT int32_t moonawk_write_stdout(uint8_t *buf, int32_t len) {
  fwrite(buf, 1, (size_t)len, stdout);
  fflush(stdout);
  return ferror(stdout) ? -1 : 0;
}

// Input command pipes for `cmd | getline`. The awk side reads the whole
// command output eagerly, mirroring the file streams, and close(cmd)
// reports the command's exit status.

#define MOONAWK_CMD_SLOTS 8

static FILE *moonawk_cmds[MOONAWK_CMD_SLOTS];

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_open(uint8_t *cmd, int32_t len) {
  int i;
  FILE *fp;
  char *text;
  for (i = 0; i < MOONAWK_CMD_SLOTS; i++) {
    if (moonawk_cmds[i] == NULL)
      break;
  }
  if (i == MOONAWK_CMD_SLOTS)
    return -1;
  text = (char *)malloc((size_t)len + 1);
  if (text == NULL)
    return -1;
  memcpy(text, cmd, (size_t)len);
  text[len] = '\0';
  fp = moonawk_popen(text, "r");
  free(text);
  if (fp == NULL)
    return -1;
  moonawk_cmds[i] = fp;
  return i;
}

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_read(int32_t id, uint8_t *buf,
                                            int32_t len) {
  size_t n;
  if (id < 0 || id >= MOONAWK_CMD_SLOTS || moonawk_cmds[id] == NULL)
    return -1;
  n = fread(buf, 1, (size_t)len, moonawk_cmds[id]);
  if (n == 0) {
    if (ferror(moonawk_cmds[id]))
      return -1;
    return 0;
  }
  return (int32_t)n;
}

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_close(int32_t id) {
  int status;
  if (id < 0 || id >= MOONAWK_CMD_SLOTS || moonawk_cmds[id] == NULL)
    return -1;
  status = moonawk_pclose(moonawk_cmds[id]);
  moonawk_cmds[id] = NULL;
  if (status < 0)
    return -1;
#ifdef _WIN32
  return status;
#else
  return WIFEXITED(status) ? WEXITSTATUS(status) : status;
#endif
}
