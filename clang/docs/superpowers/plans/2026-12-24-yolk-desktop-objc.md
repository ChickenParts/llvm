# Yolk desktop Objective-C Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Implement the compiler side of #468 for the native Yolk runtime.
**Architecture:** Extend v1 module feature flags and fixed extension metadata records. Use typed Yolk-prefixed runtime hooks.
**Tech Stack:** Clang Objective-C CodeGen, LLVM IR/ELF, FileCheck and Ninja.
**Spec:** clang/docs/superpowers/specs/2026-12-24-yolk-desktop-objc-design.md.

## Tasks

- [x] Establish versioned feature flags, common extension records and ABI header; verify old v1-only emission remains unchanged.
- [x] Implement protocols and conformance metadata, then categories; test optional, inherited, class and instance declarations and typed references.
- [x] Implement static string objects and class selection; test embedded NUL, UTF-8, length, object relocation, and global initializer.
- [x] Implement strong/copy property setters, enumeration and cleanup pools; test atomic rejection, early return cleanup and nil enumeration.
- [x] Implement native block symbols, descriptors and capture helpers; test literal, capture, byref, object/block capture and property; ensure no foreign symbols.
- [x] Test emitted ELF sections, relocations, flags, unsupported targets and old v1 fixtures. Build separately before integrating and updating the shared compiler.
