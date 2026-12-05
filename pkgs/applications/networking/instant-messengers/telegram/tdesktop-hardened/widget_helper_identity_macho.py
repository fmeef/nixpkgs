# Inserted into Telegram/cmake/widget_helper_identity.py ahead of main() by the
# nix build: Apple's `codesign --display` is not available in the sandbox (sigtool's
# codesign only signs), so the helper's embedded signature is read straight from
# the Mach-O file instead. Replaces cdhashes() and keeps its checks.

import hashlib as _hashlib
import struct as _struct

_LC_CODE_SIGNATURE = 0x1D
_CSMAGIC_EMBEDDED_SIGNATURE = 0xFADE0CC0
_CSMAGIC_CODEDIRECTORY = 0xFADE0C02
_CSMAGIC_EMBEDDED_ENTITLEMENTS = 0xFADE7171
_CSSLOT_CODEDIRECTORY = 0
_CSSLOT_ENTITLEMENTS = 5
_CSSLOT_ALTERNATE_CODEDIRECTORIES = range(0x1000, 0x1005)
_CS_ADHOC = 0x2
_CS_RUNTIME = 0x10000
_CS_HASHTYPE_SHA1 = 1
_CS_HASHTYPE_SHA256 = 2
_CPU_TYPES = {0x01000007: 'x86_64', 0x0100000C: 'arm64'}


def _macho_slices(data):
    magic = _struct.unpack_from('>I', data, 0)[0]
    if magic == 0xCAFEBABE:
        count = _struct.unpack_from('>I', data, 4)[0]
        for index in range(count):
            _cpu, _sub, offset, size, _align = _struct.unpack_from(
                '>iiIII', data, 8 + index * 20)
            yield data[offset:offset + size]
    else:
        yield data


def _macho_signature(image):
    if _struct.unpack_from('<I', image, 0)[0] != 0xFEEDFACF:
        raise RuntimeError('the helper is not a 64-bit Mach-O executable')
    cputype, cpusubtype = _struct.unpack_from('<ii', image, 4)
    ncmds = _struct.unpack_from('<I', image, 16)[0]
    arch = _CPU_TYPES.get(cputype & 0xFFFFFFFF)
    if arch is None:
        raise RuntimeError('the helper has an unknown architecture')
    if arch == 'arm64' and (cpusubtype & 0xFF) == 2:
        arch = 'arm64e'
    offset = 32
    for _ in range(ncmds):
        cmd, cmdsize = _struct.unpack_from('<II', image, offset)
        if cmd == _LC_CODE_SIGNATURE:
            dataoff, datasize = _struct.unpack_from('<II', image, offset + 8)
            return arch, image[dataoff:dataoff + datasize]
        offset += cmdsize
    raise RuntimeError('the ' + arch + ' slice is not signed')


def _macho_blobs(signature, name):
    magic, _length, count = _struct.unpack_from('>III', signature, 0)
    if magic != _CSMAGIC_EMBEDDED_SIGNATURE:
        raise RuntimeError(name + ' has no embedded signature')
    blobs = {}
    for index in range(count):
        slot, offset = _struct.unpack_from('>II', signature, 12 + index * 8)
        _magic, length = _struct.unpack_from('>II', signature, offset)
        blobs[slot] = signature[offset:offset + length]
    return blobs


def _macho_code_directory(blobs, name):
    directories = [
        blobs[slot]
        for slot in [_CSSLOT_CODEDIRECTORY, *_CSSLOT_ALTERNATE_CODEDIRECTORIES]
        if slot in blobs
        and _struct.unpack_from('>I', blobs[slot], 0)[0] == _CSMAGIC_CODEDIRECTORY
    ]
    if not directories:
        raise RuntimeError(name + ' has no code directory')
    # codesign reports the CDHash of the strongest code directory
    for directory in directories:
        if directory[37] == _CS_HASHTYPE_SHA256:
            return directory, 'sha256'
    for directory in directories:
        if directory[37] == _CS_HASHTYPE_SHA1:
            return directory, 'sha1'
    raise RuntimeError(name + ' has an unsupported code directory hash type')


def cdhashes(helper, identifier, expected, entitlements_file):
    digests = []
    for image in _macho_slices(helper.read_bytes()):
        arch, signature = _macho_signature(image)
        name = 'the ' + arch + ' slice'
        blobs = _macho_blobs(signature, name)
        directory, hash_name = _macho_code_directory(blobs, name)
        flags, _hash_offset, ident_offset = _struct.unpack_from(
            '>III', directory, 12)
        if not flags & _CS_ADHOC:
            raise RuntimeError(name + ' is not signed ad-hoc')
        if identifier is not None:
            found = directory[ident_offset:directory.index(b'\0', ident_offset)]
            if found.decode() != identifier:
                raise RuntimeError(name + ' has no identifier ' + identifier)
        if not flags & _CS_RUNTIME:
            raise RuntimeError(name + ' has no hardened runtime flag')
        keys = {}
        entitlements_blob = blobs.get(_CSSLOT_ENTITLEMENTS)
        if entitlements_blob is not None:
            if _struct.unpack_from('>I', entitlements_blob, 0)[0] != _CSMAGIC_EMBEDDED_ENTITLEMENTS:
                raise RuntimeError(name + ' has unreadable entitlements')
            text = entitlements_blob[8:].strip(b'\0').strip()
            if text:
                keys = plistlib.loads(text)
        found = differences(keys, expected)
        if found:
            listed = ', '.join(found)
            if entitlements_file is None:
                raise RuntimeError(name + ' has entitlements: ' + listed)
            raise RuntimeError(
                name + "'s entitlements differ from "
                + entitlements_file.name + ': ' + listed)
        digest = _hashlib.new(hash_name, directory).hexdigest()[:40]
        digests.append((arch, digest))
    return digests


