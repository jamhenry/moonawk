#include "moonbit.h"
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>

#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#include <wchar.h>
#include <windows.h>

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
#include <fcntl.h>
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

// Command pipes: `cmd | getline` reads through "r" handles (streamed with
// read(2) so partial output is available before the buffer fills), and
// `print | cmd` writes through "w" handles. close() follows onetrueawk:
// 0 on success, -1 when pclose() fails.

static FILE **moonawk_cmds = NULL;
static size_t moonawk_cmds_cap = 0;

static int32_t cmd_open_mode(uint8_t *cmd, int32_t len, const char *mode) {
  size_t i;
  FILE *fp;
  char *text;
  for (i = 0; i < moonawk_cmds_cap; i++) {
    if (moonawk_cmds[i] == NULL)
      break;
  }
  if (i == moonawk_cmds_cap) {
    size_t ncap = moonawk_cmds_cap == 0 ? 16 : moonawk_cmds_cap * 2;
    FILE **ncmds = (FILE **)realloc(moonawk_cmds, ncap * sizeof(FILE *));
    if (ncmds == NULL)
      return -1;
    memset(ncmds + moonawk_cmds_cap, 0,
           (ncap - moonawk_cmds_cap) * sizeof(FILE *));
    moonawk_cmds = ncmds;
    moonawk_cmds_cap = ncap;
  }
  text = (char *)malloc((size_t)len + 1);
  if (text == NULL)
    return -1;
  memcpy(text, cmd, (size_t)len);
  text[len] = '\0';
  fp = moonawk_popen(text, mode);
  free(text);
  if (fp == NULL)
    return -1;
#ifndef _WIN32
  (void)fcntl(fileno(fp), F_SETFD, FD_CLOEXEC);
#endif
  moonawk_cmds[i] = fp;
  return (int32_t)i;
}

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_open(uint8_t *cmd, int32_t len) {
  return cmd_open_mode(cmd, len, "r");
}

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_open_w(uint8_t *cmd, int32_t len) {
  return cmd_open_mode(cmd, len, "w");
}

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_read(int32_t id, uint8_t *buf,
                                            int32_t len) {
  int fd;
  if (id < 0 || (size_t)id >= moonawk_cmds_cap || moonawk_cmds[id] == NULL)
    return -1;
#ifdef _WIN32
  fd = _fileno(moonawk_cmds[id]);
  if (fd < 0)
    return -1;
  {
    int n = _read(fd, buf, (unsigned)len);
    return n < 0 ? -1 : (int32_t)n;
  }
#else
  fd = fileno(moonawk_cmds[id]);
  if (fd < 0)
    return -1;
  {
    ssize_t n;
    do {
      n = read(fd, buf, (size_t)len);
    } while (n < 0 && errno == EINTR);
    return n < 0 ? -1 : (int32_t)n;
  }
#endif
}

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_close(int32_t id) {
  int status;
  if (id < 0 || (size_t)id >= moonawk_cmds_cap || moonawk_cmds[id] == NULL)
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

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_write(int32_t id, uint8_t *buf,
                                             int32_t len) {
  FILE *fp;
  if (id < 0 || (size_t)id >= moonawk_cmds_cap || moonawk_cmds[id] == NULL)
    return -1;
  fp = moonawk_cmds[id];
  if (len > 0)
    fwrite(buf, 1, (size_t)len, fp);
  fflush(fp);
  return ferror(fp) ? -1 : 0;
}

MOONBIT_FFI_EXPORT int32_t moonawk_cmd_close_w(int32_t id) {
  int status;
  if (id < 0 || (size_t)id >= moonawk_cmds_cap || moonawk_cmds[id] == NULL)
    return -1;
  status = moonawk_pclose(moonawk_cmds[id]);
  moonawk_cmds[id] = NULL;
  return status == -1 ? -1 : 0;
}

// system(): returns the command's exit status like onetrueawk, WTERMSIG+256
// (plus 256 for a core dump) on a signal death, -1 when system(3) fails.
MOONBIT_FFI_EXPORT int32_t moonawk_system(uint8_t *cmd, int32_t len) {
  char *text;
  int status;
  text = (char *)malloc((size_t)len + 1);
  if (text == NULL)
    return -1;
  memcpy(text, cmd, (size_t)len);
  text[len] = '\0';
  fflush(stdout);
  status = system(text);
  free(text);
#ifdef _WIN32
  return status;
#else
  if (status == -1)
    return -1;
  if (WIFEXITED(status))
    return WEXITSTATUS(status);
  if (WIFSIGNALED(status)) {
    int estatus = WTERMSIG(status) + 256;
#ifdef WCOREDUMP
    if (WCOREDUMP(status))
      estatus += 256;
#endif
    return estatus;
  }
  return 0;
#endif
}

// `print > "/dev/stderr"`.
MOONBIT_FFI_EXPORT int32_t moonawk_write_stderr(uint8_t *buf, int32_t len) {
  fwrite(buf, 1, (size_t)len, stderr);
  fflush(stderr);
  return ferror(stderr) ? -1 : 0;
}

// Sequential input files for `getline < file` and main file operands. x/fs
// reads with pread(), which cannot stream FIFOs or character devices; these
// use raw sequential read(2) / _read() on an owned descriptor. Directories
// are rejected at open time so `getline < dir` returns -1 instead of failing.

MOONBIT_FFI_EXPORT int32_t moonawk_open_read(uint8_t *path, int32_t len) {
  char *text = (char *)malloc((size_t)len + 1);
  int32_t fd = -1;
  if (text == NULL)
    return -1;
  if (len > 0)
    memcpy(text, path, (size_t)len);
  text[len] = '\0';
#ifdef _WIN32
  {
    int wlen = MultiByteToWideChar(CP_UTF8, 0, text, len, NULL, 0);
    if (wlen > 0) {
      wchar_t *wpath = (wchar_t *)malloc((size_t)(wlen + 1) * sizeof(wchar_t));
      if (wpath != NULL) {
        if (MultiByteToWideChar(CP_UTF8, 0, text, len, wpath, wlen) == wlen) {
          wpath[wlen] = L'\0';
          fd = (int32_t)_wopen(wpath, _O_RDONLY | _O_BINARY | _O_NOINHERIT);
        }
        free(wpath);
      }
    } else {
      fd = (int32_t)_open(text, _O_RDONLY | _O_BINARY | _O_NOINHERIT);
    }
  }
  if (fd >= 0) {
    struct _stat st;
    if (_fstat((int)fd, &st) == 0 && (st.st_mode & _S_IFMT) == _S_IFDIR) {
      _close((int)fd);
      fd = -1;
    }
  }
#else
  {
    int flags = O_RDONLY;
#ifdef O_CLOEXEC
    flags |= O_CLOEXEC;
#endif
    fd = (int32_t)open(text, flags);
  }
  if (fd >= 0) {
    struct stat st;
#ifdef FD_CLOEXEC
    (void)fcntl((int)fd, F_SETFD, FD_CLOEXEC);
#endif
    if (fstat((int)fd, &st) == 0 && S_ISDIR(st.st_mode)) {
      close((int)fd);
      fd = -1;
    }
  }
#endif
  free(text);
  return fd;
}

MOONBIT_FFI_EXPORT int32_t moonawk_read_fd(int32_t fd, uint8_t *buf,
                                           int32_t len) {
  if (fd < 0)
    return -1;
  if (len <= 0)
    return 0;
#ifdef _WIN32
  {
    int n;
    do {
      n = _read((int)fd, buf, (unsigned)len);
    } while (n < 0 && errno == EINTR);
    return n < 0 ? -1 : (int32_t)n;
  }
#else
  {
    ssize_t n;
    do {
      n = read((int)fd, buf, (size_t)len);
    } while (n < 0 && errno == EINTR);
    return n < 0 ? -1 : (int32_t)n;
  }
#endif
}

MOONBIT_FFI_EXPORT int32_t moonawk_close_fd(int32_t fd) {
  if (fd < 0)
    return -1;
#ifdef _WIN32
  return _close((int)fd) == 0 ? 0 : -1;
#else
  return close((int)fd) == 0 ? 0 : -1;
#endif
}
