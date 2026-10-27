#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'tmpdir'

source = File.realpath(ARGV.fetch(0))
original = File.realpath(ARGV.fetch(1))
def extract(text, from, to)
  start = text.index(from) or abort "missing #{from}"
  finish = text.index(to, start) or abort "missing #{to}"
  text[start...finish]
end
Dir.mktmpdir('windowserver-behavior-', '/mnt/build/llvm') do |dir|
  variants = {
    'derived-displacement' => [source, source, 'd', true],
    'original-displacement' => [original, source, 'd', false],
    'derived-oversized' => [source, source, 'o', true],
    'original-oversized' => [original, source, 'o', false],
    'derived-matrix' => [source, source, 'm', true],
    'original-matrix' => [source, original, 'm', false]
  }
  variants.each do |name, (cache_root, font_root, scenario, expected_success)|
    cache = File.binread(File.join(cache_root, 'cacheimpl.c'))
    font = File.binread(File.join(font_root, 'fontshow.c'))
    cache_functions = extract(cache, 'private procedure FreeHdr(', 'private procedure UnlinkEntry(') +
      extract(cache, 'private procedure DisposeEntry(', 'private PCacheEntHdr Lookup(') +
      extract(cache, 'private procedure AddEntry(', '/* globals */') +
      extract(cache, 'public boolean CacheAddEntry(', 'public procedure CacheRemoveEntry(')
    font_function = extract(font, 'private procedure GetShowFlushArgs(', 'public boolean ShowByName(')
    path = File.join(dir, 'fixture.c')
    File.write(path, <<~C + cache_functions + <<~C + font_function + <<~C)
      #include <stdlib.h>
      #include <stdio.h>
      #define private static
      #define public
      #define procedure void
      #define boolean int
      #define true 1
      #define false 0
      #define CacheStat(x)
      #define RAISE(x,y) abort()
      typedef struct Links { struct Links *next; } Links;
      typedef struct Entry { Links hashChain, LRUChain; void *data; int tag, size, hashId; } Entry, *PCacheEntHdr;
      typedef int CaTag;
      typedef void *CaData;
      typedef struct Procs { void (*CPFreeEntry)(void *, int); } Procs;
      typedef struct Cache { PCacheEntHdr availHdrs, tooBig; Procs *procs; int curSize, limit; Links hashTbl[1], LRUChain; } Cache, *PCache;
      static int freed;
      static Entry fresh, displaced;
      static PCacheEntHdr AllocHdr(PCache cache) { (void)cache; return &fresh; }
      static PCacheEntHdr DisplaceEntries(PCache cache, int *needed) { (void)needed; cache->curSize = 0; return &displaced; }
      static void InsertLink(Links *a, Links *b) { (void)a; (void)b; }
      static PCacheEntHdr Lookup(PCache c, CaTag t, int *id) { (void)c; (void)t; *id = 0; return NULL; }
      static void free_entry(void *data, int flag) { if (data != &displaced || flag != 1) abort(); ++freed; }
    C
      typedef struct { float value[6]; } Mtx;
      typedef struct { int unused; } Object;
      typedef struct { char *name; int nameLength, font; Mtx *matrix; void *horizMetrics, *vertMetrics; } DevFlushMaskArgs;
      typedef struct { int hMetrics, vMetrics; } ShowState;
      static ShowState state, *ss = &state;
      static void GetFontAndCharInfo(Object *pcn, char **name, int *length, int *font, Mtx *matrix) {
        int i; (void)pcn; (void)name; (void)length; (void)font;
        for (i = 0; i < 6; ++i) matrix->value[i] = (float)(i + 1);
      }
    C
      int main(int argc, char **argv) {
        Procs procs = { free_entry }; Cache cache = {0}; int payload = 7;
        Mtx matrix = {{0}}; DevFlushMaskArgs args = {0}; Object object = {0}; int i;
        if (argc != 2) return 5;
        cache.procs = &procs; cache.limit = 10;
        if (argv[1][0] == 'd') {
          cache.curSize = 10; displaced.data = &displaced;
          if (!CacheAddEntry(&cache, 1, &payload, 5) || freed != 1 || cache.availHdrs != &displaced) return 1;
        } else if (argv[1][0] == 'o') {
          if (CacheAddEntry(&cache, 2, &payload, 11) || freed != 0 || cache.tooBig != NULL || cache.availHdrs != &fresh) return 2;
        } else if (argv[1][0] == 'm') {
          args.matrix = &matrix; GetShowFlushArgs(&object, &args);
          if (args.matrix != &matrix || args.horizMetrics != &state.hMetrics || args.vertMetrics != &state.vMetrics) return 3;
          for (i = 0; i < 6; ++i) if (matrix.value[i] != i + 1) return 4;
        } else return 5;
        return 0;
      }
    C
    compiler = ENV.fetch('CC', 'cc')
    output, status = Open3.capture2e(compiler, '-std=gnu89', path, '-o', File.join(dir, 'fixture'))
    abort "fixture compile failed:\n#{output}" unless status.success?
    output, status = Open3.capture2e(File.join(dir, 'fixture'), scenario, chdir: dir, rlimit_core: 0)
    unless expected_success ? status.success? : !status.success?
      abort "#{name} fixture had unexpected status (#{status.exitstatus || status.termsig}): #{output}"
    end
  end
end
puts 'repair behavior fixtures passed: derived cleanup and storage, original-call negative controls'
