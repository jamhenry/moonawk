# Third-party notices

MoonAWK itself is licensed under the Apache License 2.0 (`LICENSE`). The
materials below are third-party test fixtures shipped with the repository and
with the source package on mooncakes.io; they are used only by the
conformance suite and are not part of the compiled library or CLI.

## The One True Awk test suite

`conformance/testdir/` (except `beebe.tar`, see below) vendors the test suite
of The One True Awk (commit `72e9b56caddb4a6f8d1405315a5183c26b8650a4`,
2026-11-06). It is distributed under the Lucent Technologies permissive
license; the full notice is in `conformance/testdir/LICENSE.onetrueawk`.
Local modifications are listed in `conformance/README.md`.

## GNU Awk test suite (`conformance/testdir/beebe.tar`)

`conformance/testdir/beebe.tar` contains the tests contributed by Nelson H. F.
Beebe from the GNU Awk (gawk) test suite; its `beebe/README` describes the
directory as "the tests for gawk". `beebe/Makefile` carries the notice:

> Copyright (C) 1988-1997 the Free Software Foundation, Inc.
>
> This file is part of GAWK, the GNU implementation of the AWK Programming
> Language.
>
> GAWK is free software; you can redistribute it and/or modify it under the
> terms of the GNU General Public License as published by the Free Software
> Foundation; either version 2 of the License, or (at your option) any later
> version.

That is GPL-2.0-or-later. The full text of the GNU General Public License,
version 2 (June 1991), is shipped in `conformance/testdir/LICENSE.GPL-2.0`
and as `beebe/COPYING` inside `beebe.tar`. The `T.beebe` suite unpacks the
archive and runs it through `beebe/Makefile`.
