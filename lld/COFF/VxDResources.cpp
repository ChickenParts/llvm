//===- VxDResources.cpp -----------------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "VxDResources.h"
#include "COFFLinkerContext.h"
#include "llvm/Object/WindowsResource.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/Format.h"
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

using namespace llvm;
using namespace llvm::object;

namespace lld::coff {
namespace {
constexpr StringLiteral vxDVersionInfoKey = "VS_VERSION_INFO";
constexpr size_t vxDFixedFileInfoSize = 52;

// VxD version resources use the Win16 VERSIONINFO layout: a WORD length, a
// byte-count WORD value length, an ANSI key, and no wType field. Modern .res
// files instead contain the Win32 layout with a wType field and UTF-16 keys
// and string values. Convert the latter to the former for the LE resource
// block. The legacy layout has no code-page field, so use the Windows-1252
// encoding used by the Win9x DDK tools and reject strings it cannot represent.
class VxDVersionInfoConverter {
public:
  explicit VxDVersionInfoConverter(ArrayRef<uint8_t> data) : data(data) {}

  Expected<std::vector<uint8_t>> convert() {
    if (looksLikeLegacyVersionInfo()) {
      auto end = validateLegacyNode(0, data.size(), 0, true);
      if (!end)
        return end.takeError();
      if (*end != data.size())
        return malformed("legacy root length does not match the resource size");
      return std::vector<uint8_t>(data.begin(), data.end());
    }

    auto end = convertWin32Node(0, data.size(), 0, true);
    if (!end)
      return end.takeError();
    if (*end != data.size())
      return malformed("root length does not match the resource size");
    if (output.size() > UINT16_MAX)
      return malformed("converted payload exceeds the 16-bit VxD length");
    write16(output, 0, static_cast<uint16_t>(output.size()));
    return std::move(output);
  }

private:
  static Error malformed(Twine reason) {
    return createStringError(inconvertibleErrorCode(),
                             "malformed VxD RT_VERSION resource: %s",
                             reason.str().c_str());
  }

  uint16_t read16(size_t offset) const {
    return support::endian::read16le(data.data() + offset);
  }

  uint32_t read32(size_t offset) const {
    return support::endian::read32le(data.data() + offset);
  }

  static void write16(std::vector<uint8_t> &bytes, size_t offset,
                      uint16_t value) {
    support::endian::write16le(bytes.data() + offset, value);
  }

  static void append16(std::vector<uint8_t> &bytes, uint16_t value) {
    size_t offset = bytes.size();
    bytes.resize(offset + sizeof(value));
    support::endian::write16le(bytes.data() + offset, value);
  }

  static size_t align4(size_t value) { return (value + 3) & ~size_t(3); }

  Error checkPadding(size_t begin, size_t end) const {
    if (end > data.size() || begin > end)
      return malformed("alignment padding is outside the resource bounds");
    for (size_t i = begin; i != end; ++i)
      if (data[i] != 0)
        return malformed("nonzero alignment padding");
    return Error::success();
  }

  bool looksLikeLegacyVersionInfo() const {
    if (data.size() < 4 + vxDVersionInfoKey.size() + 1)
      return false;
    for (size_t i = 0; i != vxDVersionInfoKey.size(); ++i)
      if (data[4 + i] != vxDVersionInfoKey[i])
        return false;
    return data[4 + vxDVersionInfoKey.size()] == 0;
  }

  static bool encodeWindows1252(uint32_t codepoint, uint8_t &result) {
    if (codepoint <= 0x7f || (codepoint >= 0xa0 && codepoint <= 0xff)) {
      result = codepoint;
      return true;
    }
    static constexpr std::pair<uint16_t, uint8_t> special[] = {
        {0x20ac, 0x80}, {0x201a, 0x82}, {0x0192, 0x83}, {0x201e, 0x84},
        {0x2026, 0x85}, {0x2020, 0x86}, {0x2021, 0x87}, {0x02c6, 0x88},
        {0x2030, 0x89}, {0x0160, 0x8a}, {0x2039, 0x8b}, {0x0152, 0x8c},
        {0x017d, 0x8e}, {0x2018, 0x91}, {0x2019, 0x92}, {0x201c, 0x93},
        {0x201d, 0x94}, {0x2022, 0x95}, {0x2013, 0x96}, {0x2014, 0x97},
        {0x02dc, 0x98}, {0x2122, 0x99}, {0x0161, 0x9a}, {0x203a, 0x9b},
        {0x0153, 0x9c}, {0x017e, 0x9e}, {0x0178, 0x9f},
    };
    for (const auto &[unicode, byte] : special) {
      if (unicode == codepoint) {
        result = byte;
        return true;
      }
    }
    return false;
  }

  Expected<std::string> readUTF16String(size_t &cursor, size_t limit) const {
    std::string result;
    bool terminated = false;
    while (cursor <= limit && limit - cursor >= 2) {
      uint16_t ch = read16(cursor);
      cursor += 2;
      if (ch == 0) {
        terminated = true;
        break;
      }

      uint32_t codepoint = ch;
      if (ch >= 0xd800 && ch <= 0xdbff) {
        if (cursor > limit || limit - cursor < 2)
          return malformed("unterminated UTF-16 surrogate pair");
        uint16_t low = read16(cursor);
        if (low < 0xdc00 || low > 0xdfff)
          return malformed("invalid UTF-16 surrogate pair");
        cursor += 2;
        codepoint = 0x10000 + ((ch - 0xd800) << 10) + (low - 0xdc00);
      } else if (ch >= 0xdc00 && ch <= 0xdfff) {
        return malformed("unpaired UTF-16 low surrogate");
      }

      uint8_t byte;
      if (!encodeWindows1252(codepoint, byte))
        return malformed("UTF-16 text is not representable in Windows-1252");
      result.push_back(static_cast<char>(byte));
    }
    if (!terminated)
      return malformed("unterminated UTF-16 key");
    return result;
  }

  Error appendUTF16Value(size_t begin, size_t byteLength,
                         size_t &convertedLength) {
    if (byteLength % 2 != 0)
      return malformed("UTF-16 value has an odd byte length");
    size_t units = byteLength / 2;
    if (units && read16(begin + byteLength - 2) != 0)
      return malformed("UTF-16 string value is not NUL-terminated");
    size_t start = output.size();
    for (size_t i = 0; i != units; ++i) {
      uint16_t ch = read16(begin + i * 2);
      uint32_t codepoint = ch;
      if (ch >= 0xd800 && ch <= 0xdbff) {
        if (i + 1 == units)
          return malformed("unterminated UTF-16 surrogate pair in value");
        uint16_t low = read16(begin + (i + 1) * 2);
        if (low < 0xdc00 || low > 0xdfff)
          return malformed("invalid UTF-16 surrogate pair in value");
        ++i;
        codepoint = 0x10000 + ((ch - 0xd800) << 10) + (low - 0xdc00);
      } else if (ch >= 0xdc00 && ch <= 0xdfff) {
        return malformed("unpaired UTF-16 low surrogate in value");
      }
      uint8_t byte;
      if (!encodeWindows1252(codepoint, byte))
        return malformed("UTF-16 value is not representable in Windows-1252");
      output.push_back(byte);
    }
    convertedLength = output.size() - start;
    return Error::success();
  }

  Expected<size_t> validateLegacyNode(size_t start, size_t limit,
                                      unsigned depth, bool root) const {
    if (depth > 64)
      return malformed("version resource nesting exceeds 64 levels");
    if (start > limit || limit - start < 4)
      return malformed("truncated legacy version-info header");
    uint16_t length = read16(start);
    uint16_t valueLength = read16(start + 2);
    if (length < 4 || length > limit - start)
      return malformed("legacy node length exceeds its parent");
    size_t nodeEnd = start + length;
    size_t cursor = start + 4;
    size_t keyBegin = cursor;
    while (cursor < nodeEnd && data[cursor] != 0)
      ++cursor;
    if (cursor == nodeEnd || cursor == keyBegin)
      return malformed("invalid legacy version-info key");
    StringRef key(reinterpret_cast<const char *>(data.data() + keyBegin),
                  cursor - keyBegin);
    if (root && key != vxDVersionInfoKey)
      return malformed("legacy root key is not VS_VERSION_INFO");
    ++cursor;
    size_t keyEnd = cursor;
    size_t valueStart = align4(keyEnd);
    if (valueStart > nodeEnd)
      return malformed("legacy key padding exceeds its node");
    if (Error err = checkPadding(keyEnd, valueStart))
      return std::move(err);
    if (valueLength > nodeEnd - valueStart)
      return malformed("legacy value exceeds its node");
    if (root && valueLength != vxDFixedFileInfoSize)
      return malformed("legacy VS_FIXEDFILEINFO must be 52 bytes");
    if (root && (valueLength < 4 || read32(valueStart) != 0xFEEF04BD))
      return malformed("legacy VS_FIXEDFILEINFO signature is invalid");

    size_t valueEnd = valueStart + valueLength;
    size_t childrenStart = valueEnd;
    if (valueEnd < nodeEnd) {
      childrenStart = align4(valueEnd);
      if (childrenStart > nodeEnd)
        return malformed("legacy value padding exceeds its node");
      if (Error err = checkPadding(valueEnd, childrenStart))
        return std::move(err);
    }
    size_t childCursor = childrenStart;
    while (childCursor < nodeEnd) {
      size_t childStart = align4(childCursor);
      if (childStart > nodeEnd)
        return malformed("legacy child padding exceeds its parent");
      if (Error err = checkPadding(childCursor, childStart))
        return std::move(err);
      if (childStart == nodeEnd)
        break;
      auto childEnd = validateLegacyNode(childStart, nodeEnd, depth + 1, false);
      if (!childEnd)
        return childEnd.takeError();
      if (*childEnd <= childStart)
        return malformed("legacy child has an invalid length");
      childCursor = *childEnd;
    }
    return nodeEnd;
  }

  Expected<size_t> convertWin32Node(size_t start, size_t limit, unsigned depth,
                                    bool root) {
    if (depth > 64)
      return malformed("version resource nesting exceeds 64 levels");
    if (start > limit || limit - start < 6)
      return malformed("truncated Win32 version-info header");
    uint16_t length = read16(start);
    uint16_t valueLength = read16(start + 2);
    uint16_t type = read16(start + 4);
    if (length < 6 || length > limit - start)
      return malformed("Win32 node length exceeds its parent");
    if (type > 1 || (root && type != 0))
      return malformed("unsupported VERSIONINFO wType");
    size_t nodeEnd = start + length;
    size_t cursor = start + 6;
    auto keyOrErr = readUTF16String(cursor, nodeEnd);
    if (!keyOrErr)
      return keyOrErr.takeError();
    if (keyOrErr->empty() || (root && *keyOrErr != vxDVersionInfoKey))
      return malformed("Win32 root key is not VS_VERSION_INFO");
    size_t keyEnd = cursor;
    cursor = align4(cursor);
    if (cursor > nodeEnd)
      return malformed("Win32 key padding exceeds its node");
    if (Error err = checkPadding(keyEnd, cursor))
      return std::move(err);

    size_t inputValueLength = type == 1 ? size_t(valueLength) * 2 : valueLength;
    if (inputValueLength > nodeEnd - cursor)
      return malformed("Win32 value exceeds its node");
    if (root && valueLength != vxDFixedFileInfoSize)
      return malformed("VS_FIXEDFILEINFO must be 52 bytes");
    if (root && (inputValueLength < 4 || read32(cursor) != 0xFEEF04BD))
      return malformed("VS_FIXEDFILEINFO signature is invalid");

    size_t outputStart = output.size();
    append16(output, 0); // Length is patched after its children.
    append16(output, 0); // The output value length is in bytes.
    output.insert(output.end(), keyOrErr->begin(), keyOrErr->end());
    output.push_back(0);
    while (output.size() % 4)
      output.push_back(0);

    size_t convertedValueLength = 0;
    if (type == 1) {
      if (Error err =
              appendUTF16Value(cursor, inputValueLength, convertedValueLength))
        return std::move(err);
    } else {
      convertedValueLength = inputValueLength;
      output.insert(output.end(), data.begin() + cursor,
                    data.begin() + cursor + inputValueLength);
    }
    if (convertedValueLength > UINT16_MAX)
      return malformed("converted value exceeds the VxD value-length field");
    write16(output, outputStart + 2,
            static_cast<uint16_t>(convertedValueLength));

    size_t valueEnd = cursor + inputValueLength;
    size_t childrenStart = valueEnd;
    if (valueEnd < nodeEnd) {
      childrenStart = align4(valueEnd);
      if (childrenStart > nodeEnd)
        return malformed("Win32 value padding exceeds its node");
      if (Error err = checkPadding(valueEnd, childrenStart))
        return std::move(err);
    }
    size_t childCursor = childrenStart;
    while (childCursor < nodeEnd) {
      size_t childStart = align4(childCursor);
      if (childStart > nodeEnd)
        return malformed("Win32 child padding exceeds its parent");
      if (Error err = checkPadding(childCursor, childStart))
        return std::move(err);
      if (childStart == nodeEnd)
        break;
      while (output.size() % 4)
        output.push_back(0);
      auto childEnd = convertWin32Node(childStart, nodeEnd, depth + 1, false);
      if (!childEnd)
        return childEnd.takeError();
      if (*childEnd <= childStart)
        return malformed("Win32 child has an invalid length");
      childCursor = *childEnd;
    }

    size_t outputLength = output.size() - outputStart;
    if (outputLength > UINT16_MAX)
      return malformed("converted node exceeds the VxD length field");
    write16(output, outputStart, static_cast<uint16_t>(outputLength));
    return nodeEnd;
  }

  ArrayRef<uint8_t> data;
  std::vector<uint8_t> output;
};
} // namespace

void appendVxDVersionResource(COFFLinkerContext &ctx,
                              ArrayRef<MemoryBufferRef> resources) {
  bool found = false;
  for (MemoryBufferRef mb : resources) {
    auto resourceOrErr = WindowsResource::createWindowsResource(mb);
    if (!resourceOrErr) {
      Err(ctx) << mb.getBufferIdentifier() << ": "
               << toString(resourceOrErr.takeError());
      continue;
    }
    auto headOrErr = (*resourceOrErr)->getHeadEntry();
    if (!headOrErr) {
      Error err = headOrErr.takeError();
      if (err.isA<EmptyResError>()) {
        consumeError(std::move(err));
        continue;
      }
      Err(ctx) << mb.getBufferIdentifier() << ": " << toString(std::move(err));
      continue;
    }

    ResourceEntryRef entry = std::move(*headOrErr);
    bool end = false;
    while (!end) {
      if (entry.checkTypeString() || entry.getTypeID() != 16) {
        if (Error err = entry.moveNext(end)) {
          Err(ctx) << mb.getBufferIdentifier() << ": "
                   << toString(std::move(err));
          break;
        }
        continue;
      }
      {
        if (found) {
          Err(ctx) << mb.getBufferIdentifier()
                   << ": more than one VxD RT_VERSION resource was provided";
          break;
        }
        found = true;
        if (entry.checkNameString() || entry.getNameID() != 1) {
          Err(ctx) << mb.getBufferIdentifier()
                   << ": VxD RT_VERSION must have numeric resource ID 1";
          break;
        }
        if (entry.getMemoryFlags() != WIN_RES_PURE_MOVEABLE) {
          Err(ctx) << mb.getBufferIdentifier()
                   << ": VxD RT_VERSION has unsupported resource flags 0x"
                   << format_hex(entry.getMemoryFlags(), 4);
          break;
        }

        ArrayRef<uint8_t> data = entry.getData();
        if (data.size() > UINT32_MAX) {
          Err(ctx) << mb.getBufferIdentifier()
                   << ": VxD RT_VERSION payload exceeds 32-bit size";
          break;
        }
        auto convertedOrErr = VxDVersionInfoConverter(data).convert();
        if (!convertedOrErr) {
          Err(ctx) << mb.getBufferIdentifier() << ": "
                   << toString(convertedOrErr.takeError());
          break;
        }
        std::vector<uint8_t> &version = *convertedOrErr;

        std::vector<uint8_t> &wrapped = ctx.config.vxdVersionResource;
        wrapped.reserve(12 + version.size());
        wrapped.push_back(0xff); // Numeric resource type.
        wrapped.push_back(16);   // RT_VERSION.
        wrapped.push_back(0);
        wrapped.push_back(0xff); // Numeric resource name.
        wrapped.push_back(1);    // Resource ID 1.
        wrapped.push_back(0);
        uint16_t flags = entry.getMemoryFlags();
        size_t flagsOffset = wrapped.size();
        wrapped.resize(flagsOffset + sizeof(flags));
        support::endian::write16le(wrapped.data() + flagsOffset, flags);
        uint32_t size = static_cast<uint32_t>(version.size());
        size_t sizeOffset = wrapped.size();
        wrapped.resize(sizeOffset + sizeof(size));
        support::endian::write32le(wrapped.data() + sizeOffset, size);
        wrapped.insert(wrapped.end(), version.begin(), version.end());
      }

      if (Error err = entry.moveNext(end)) {
        Err(ctx) << mb.getBufferIdentifier() << ": "
                 << toString(std::move(err));
        break;
      }
    }
  }
}
} // namespace lld::coff
