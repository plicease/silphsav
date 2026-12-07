# Build SILPHSAV.COM for 16-bit MS-DOS with Open Watcom and libc16.
#   make                         fetch the pinned libc16 release into
#                                build/libc16, then build SILPHSAV.COM
#   make LIBC16_ROOT=../libc16   use a libc16 checkout built with its make
#   make test                    run the DOS tests under DOSBox-X
#   make test-8086               run them on DOSBox-X's emulated 8086
#   make check-8086              check SILPHSAV.COM has 8086 instructions
#                                only (and test the checker)
#   make dist                    build the release ZIP in build/
#   make distcheck               build it and check its layout
#   make clean                   remove build outputs (keeps build/)
#   make distclean               also remove build/ (libc16, Watcom, ZIP)
#
# SILPHSAV.COM is compiled and linked against libc16 only (its ABI is in
# libc16's docs/ABI.md), with the Open Watcom snapshot libc16 was built
# with: the libc16 tree's tools/fetch-watcom fetches it into build/tools.
#
# libc16 has no tiny model, so SILPHSAV.COM is a small-model MZ
# executable with a .COM name; DOS loads it by its MZ signature (see
# README.md, "Deviations from hello16").

PROG = SILPHSAV.COM
OBJS = silphsav.obj save.obj decode.obj encode.obj

LIBC16_ROOT ?= build/libc16
# A release tree, or a checkout, whose make stages the same layout in
# build/stage.
LIBC16_DIR  := $(if $(wildcard $(LIBC16_ROOT)/build/stage/VERSION),$(LIBC16_ROOT)/build/stage,$(LIBC16_ROOT))
LIBC16      := $(LIBC16_DIR)/lib/LIBC16.LIB
TOOLS_ENV   := build/tools.env
WATCOM_ENV   = . ./$(TOOLS_ENV) && PATH=$$WATCOM/binl64:$$PATH

VERSION := $(shell cat VERSION)

CC     = wcc
CFLAGS = -q -zq -zl -zld -x -ms -0 -os -s -bt=dos -wx -we \
         -I$(LIBC16_DIR)/include '-DVERSION="$(VERSION)"'

DIST     = silphsav-$(VERSION)
DIST_ZIP = build/$(DIST).zip
DIST_FILES = $(PROG) README.md LICENSE docs/INI-FORMAT.md \
             docs/SILPHEED-SAVE-FORMAT.md docs/TESTING.md

$(PROG): $(OBJS) $(LIBC16) $(TOOLS_ENV)
	$(WATCOM_ENV) && wlink option quiet, nodefaultlibs, map=silphsav.map \
	  format dos name $@ file { $(OBJS) } library $(LIBC16)

%.obj: %.c save.h VERSION $(LIBC16) $(TOOLS_ENV)
	$(WATCOM_ENV) && $(CC) $(CFLAGS) -fo=$@ $<

# A test helper: runs a program with its standard error on standard
# output, so that tests/run.sh can see diagnostics.
tests/ERR2OUT.EXE: tests/err2out.c $(LIBC16) $(TOOLS_ENV)
	$(WATCOM_ENV) && $(CC) $(CFLAGS) -fo=tests/err2out.obj tests/err2out.c \
	  && wlink option quiet, nodefaultlibs format dos name $@ \
	     file tests/err2out.obj library $(LIBC16)

# The pinned libc16 release (scripts/fetch-libc16). A LIBC16_ROOT given
# on the command line must already be built.
ifeq ($(LIBC16_ROOT),build/libc16)
$(LIBC16): scripts/fetch-libc16
	scripts/fetch-libc16 $(LIBC16_ROOT)
endif

# The Open Watcom snapshot libc16 names, as shell assignments.
$(TOOLS_ENV): $(LIBC16)
	mkdir -p build
	watcom=$$(sh $(LIBC16_DIR)/tools/fetch-watcom $(CURDIR)/build/tools) \
	  && printf 'WATCOM=%s\nexport WATCOM\n' "$$watcom" > $@

test: $(PROG) tests/ERR2OUT.EXE
	sh tests/run.sh $(CURDIR)/$(PROG)

# The same tests with DOSBox-X emulating an 8086 (docs/TESTING.md).
test-8086: $(PROG) tests/ERR2OUT.EXE
	CPUTYPE=8086 sh tests/run.sh $(CURDIR)/$(PROG)

# Every instruction of every module linked into SILPHSAV.COM, from its
# map, must be an 8086 one; then the checker's own tests.
check-8086: $(PROG)
	$(WATCOM_ENV) && sh scripts/check-8086 silphsav.map \
	  && sh tests/check-8086.sh

# The release ZIP: SILPHSAV.COM and its documentation in one directory,
# keeping their paths (docs/ stays docs/, so README.md's links work).
# The times of every file and directory are fixed and entries sorted, so
# the same inputs give the same bytes. distcheck checks the layout.
dist: $(DIST_ZIP)

$(DIST_ZIP): $(DIST_FILES) VERSION Makefile
	rm -rf build/$(DIST) $@
	mkdir -p build/$(DIST)
	tar cf - $(DIST_FILES) | tar xf - -C build/$(DIST)
	find build/$(DIST) -exec touch -d 1980-01-01T00:00:00Z {} +
	cd build && TZ=UTC find $(DIST) | LC_ALL=C sort | \
	  TZ=UTC zip -q -X -@ $(DIST).zip

distcheck: $(DIST_ZIP)
	sh tests/dist.sh $(DIST_ZIP) $(PROG)

clean:
	rm -f *.o *.obj *.err *.map $(PROG) tests/*.obj tests/ERR2OUT.EXE
	rm -rf build/silphsav-*

distclean: clean
	rm -rf build

.PHONY: test test-8086 check-8086 dist distcheck clean distclean
