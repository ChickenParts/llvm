//===- VxDModuleDefinition.cpp ---------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "VxDModuleDefinition.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/Object/COFFModuleDefinition.h"

using namespace llvm;
using namespace llvm::object;

namespace lld::coff {
namespace {
enum class Section { None, Exports, Segments, Imports };

std::pair<StringRef, StringRef> takeWord(StringRef text) {
  text = text.trim();
  size_t end = text.find_first_of(" \t\r\n");
  if (end == StringRef::npos)
    return {text, {}};
  return {text.take_front(end), text.drop_front(end).trim()};
}

StringRef unquote(StringRef text) {
  text = text.trim();
  if (text.size() >= 2 && ((text.front() == '"' && text.back() == '"') ||
                           (text.front() == '\'' && text.back() == '\'')))
    return text.drop_front().drop_back();
  return text;
}

bool isDecorated(StringRef symbol, bool mingw) {
  return symbol.starts_with("@") || symbol.contains("@@") ||
         symbol.starts_with("?") || (!mingw && symbol.contains('@'));
}

Error parseError(MemoryBufferRef mb, unsigned line, Twine message) {
  return createStringError(inconvertibleErrorCode(), "%s:%u: %s",
                           mb.getBufferIdentifier().str().c_str(), line,
                           message.str().c_str());
}

bool isTopLevelDirective(StringRef word) {
  return llvm::StringSwitch<bool>(word.lower())
      .Case("library", true)
      .Case("vxd", true)
      .Case("name", true)
      .Case("exetype", true)
      .Case("description", true)
      .Case("exports", true)
      .Case("segments", true)
      .Case("imports", true)
      .Case("code", true)
      .Case("data", true)
      .Case("stacksize", true)
      .Case("heapsize", true)
      .Case("version", true)
      .Default(false);
}
} // namespace

Expected<VxDModuleDefinition>
parseVxDModuleDefinition(MemoryBufferRef mb, COFF::MachineTypes machine,
                         bool mingw) {
  VxDModuleDefinition result;
  Section section = Section::None;
  std::string exportsText = "EXPORTS\n";
  StringRef input = mb.getBuffer();
  unsigned lineNumber = 0;

  while (!input.empty()) {
    auto [line, rest] = input.split('\n');
    input = rest;
    ++lineNumber;
    line = line.split(';').first.trim();
    if (line.empty())
      continue;

    auto [word, args] = takeWord(line);
    if (word.equals_insensitive("EXPORTS")) {
      section = Section::Exports;
      continue;
    }
    if (word.equals_insensitive("SEGMENTS")) {
      section = Section::Segments;
      continue;
    }
    if (word.equals_insensitive("IMPORTS")) {
      section = Section::Imports;
      continue;
    }

    if (word.equals_insensitive("LIBRARY") || word.equals_insensitive("VXD") ||
        word.equals_insensitive("NAME")) {
      auto [name, options] = takeWord(args);
      if (name.empty())
        return parseError(mb, lineNumber, "VxD module name expected");
      if (!result.name.empty() && result.name != unquote(name))
        return parseError(mb, lineNumber, "conflicting VxD module names");
      result.name = unquote(name).str();
      while (!options.empty()) {
        auto [option, tail] = takeWord(options);
        options = tail;
        if (option.equals_insensitive("DYNAMIC"))
          result.dynamic = true;
      }
      section = Section::None;
      continue;
    }

    if (word.equals_insensitive("EXETYPE")) {
      if (!args.equals_insensitive("DEV386"))
        return parseError(mb, lineNumber, "VxD EXETYPE must be DEV386");
      section = Section::None;
      continue;
    }

    if (word.equals_insensitive("DESCRIPTION")) {
      result.description = unquote(args).str();
      section = Section::None;
      continue;
    }

    // These standard module-definition directives are not used in an LE
    // image. Treat them as top-level delimiters so they cannot be consumed as
    // an export, segment, or import declaration.
    if (word.equals_insensitive("CODE") || word.equals_insensitive("DATA") ||
        word.equals_insensitive("STACKSIZE") ||
        word.equals_insensitive("HEAPSIZE") ||
        word.equals_insensitive("VERSION")) {
      section = Section::None;
      continue;
    }

    if (section == Section::Exports) {
      exportsText.append(line.begin(), line.end());
      exportsText.push_back('\n');
      continue;
    }

    if (section == Section::Segments) {
      auto [name, attributes] = takeWord(line);
      if (name.empty())
        return parseError(mb, lineNumber, "segment name expected");
      VxDSectionFlags flags;
      while (!attributes.empty()) {
        auto [attribute, tail] = takeWord(attributes);
        attributes = tail;
        if (attribute.equals_insensitive("CLASS")) {
          auto [className, remaining] = takeWord(attributes);
          if (className.empty())
            return parseError(mb, lineNumber, "segment class name expected");
          flags.className = unquote(className).str();
          attributes = remaining;
        } else if (attribute.equals_insensitive("PRELOAD")) {
          flags.preload = true;
        } else if (attribute.equals_insensitive("DISCARDABLE")) {
          flags.discardable = true;
        } else if (attribute.equals_insensitive("NONDISCARDABLE")) {
          flags.discardable = false;
        } else if (attribute.equals_insensitive("FIXED") ||
                   attribute.equals_insensitive("LOCKED") ||
                   attribute.equals_insensitive("RESIDENT")) {
          flags.locked = true;
        } else if (attribute.equals_insensitive("MOVEABLE")) {
          flags.locked = false;
        } else if (attribute.equals_insensitive("SHARED")) {
          flags.shared = true;
        } else if (attribute.equals_insensitive("CONFORMING")) {
          flags.conforming = true;
        } else {
          return parseError(mb, lineNumber,
                            Twine("unsupported VxD segment attribute '") +
                                attribute + "'");
        }
      }
      if (!result.sections.try_emplace(name, std::move(flags)).second)
        return parseError(mb, lineNumber,
                          Twine("duplicate VxD segment '") + name + "'");
      continue;
    }

    if (section == Section::Imports) {
      auto [localName, target] = line.split('=');
      localName = localName.trim();
      target = target.trim();
      if (localName.empty() || target.empty() || target == line)
        return parseError(mb, lineNumber,
                          "VxD import must be local_name=MODULE.name");

      auto [module, importedName] = target.split('.');
      if (module.empty() || importedName.empty())
        return parseError(
            mb, lineNumber,
            "VxD import target must be MODULE.name or MODULE.ordinal");

      VxDImport imported;
      imported.module = unquote(module).str();
      importedName = unquote(importedName);
      if (importedName.consume_front("#") ||
          (!importedName.empty() && llvm::isDigit(importedName.front()))) {
        if (importedName.getAsInteger(10, imported.ordinal))
          return parseError(mb, lineNumber,
                            "VxD import ordinal must be an unsigned integer");
        if (imported.ordinal == 0 || imported.ordinal > 0xffff)
          return parseError(mb, lineNumber,
                            "VxD import ordinal must be in the range 1..65535");
        imported.byOrdinal = true;
      } else {
        imported.name = importedName.str();
      }

      std::string symbolName = localName.str();
      if (machine == COFF::IMAGE_FILE_MACHINE_I386 &&
          !isDecorated(localName, mingw))
        symbolName.insert(symbolName.begin(), '_');
      if (!result.imports.try_emplace(symbolName, std::move(imported)).second)
        return parseError(mb, lineNumber,
                          Twine("duplicate VxD import binding '") + symbolName +
                              "'");
      continue;
    }

    if (isTopLevelDirective(word))
      return parseError(mb, lineNumber,
                        Twine("unexpected module directive '") + word + "'");
    return parseError(mb, lineNumber,
                      Twine("directive outside VxD section: '") + word + "'");
  }

  auto parsed = parseCOFFModuleDefinition(
      MemoryBufferRef(StringRef(exportsText), mb.getBufferIdentifier()),
      machine, mingw);
  if (!parsed)
    return parsed.takeError();
  result.exports = std::move(parsed->Exports);
  return result;
}
} // namespace lld::coff
