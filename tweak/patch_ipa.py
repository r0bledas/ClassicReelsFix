#!/usr/bin/env python3
import struct, sys, os

WORK_APP = "/Users/raudel/Documents/instaregramRE/work/Payload/Instagram.app"
FB_PATH = os.path.join(WORK_APP, "Frameworks/FBSharedFramework.framework/FBSharedFramework")
IG_PATH = os.path.join(WORK_APP, "Instagram")
DYLIB_LOAD_PATH = "@executable_path/Frameworks/ClassicReelsFix.dylib"

def patch_fb_prism_theme():
    with open(FB_PATH, "r+b") as f:
        f.seek(0x2fdb58)
        orig = f.read(8)
        expected = bytes.fromhex("fd7bbfa9fd030091")  # stp x29, x30, [sp, #-0x10]!; mov x29, sp
        patched = bytes.fromhex("000080d2c0035fd6")   # mov x0, #0; ret
        if orig == patched:
            print("[FBSharedFramework] 0x2fdb58 already patched.")
            return
        if orig != expected:
            raise RuntimeError(f"Unexpected bytes at 0x2fdb58: {orig.hex()} (expected {expected.hex()})")
        f.seek(0x2fdb58)
        f.write(patched)
        print("[FBSharedFramework] Patched 0x2fdb58 -> mov x0, #0; ret (classic pure-black fallback).")

def inject_lc_load_dylib():
    with open(IG_PATH, "r+b") as f:
        header = f.read(32)
        magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack("<IIIIIIII", header)
        if magic != 0xfeedfacf:
            raise RuntimeError(f"Unexpected Mach-O magic: 0x{magic:x}")

        cmds_bytes = f.read(sizeofcmds)
        if DYLIB_LOAD_PATH.encode() in cmds_bytes:
            print(f"[Instagram] {DYLIB_LOAD_PATH} already injected.")
            return

        # Verify free header padding before first section
        off = 0
        min_off = 1 << 60
        for _ in range(ncmds):
            cmd, cmdsize = struct.unpack_from("<II", cmds_bytes, off)
            if cmd == 0x19:  # LC_SEGMENT_64
                nsects = struct.unpack_from("<I", cmds_bytes, off + 64)[0]
                soff = off + 72
                for _s in range(nsects):
                    fileoff = struct.unpack_from("<I", cmds_bytes, soff + 48)[0]
                    if 0 < fileoff < min_off:
                        min_off = fileoff
                    soff += 80
            off += cmdsize

        name_bytes = DYLIB_LOAD_PATH.encode("utf-8") + b"\x00"
        raw_size = 24 + len(name_bytes)
        cmdsize = (raw_size + 7) & ~7
        pad = b"\x00" * (cmdsize - raw_size)

        header_end = 32 + sizeofcmds
        free_space = min_off - header_end
        if cmdsize > free_space:
            raise RuntimeError(f"Not enough header space: need {cmdsize}, have {free_space}")

        # Verify padding region is all zeros
        f.seek(header_end)
        existing_pad = f.read(cmdsize)
        if any(b != 0 for b in existing_pad):
            raise RuntimeError("Header padding is not zeroed; refusing to overwrite.")

        # Build LC_LOAD_DYLIB (0xc)
        # struct dylib_command { uint32 cmd, cmdsize, name_offset, timestamp, current_version, compatibility_version }
        lc = struct.pack("<IIIIII", 0xc, cmdsize, 24, 2, 0x00010000, 0x00010000) + name_bytes + pad
        assert len(lc) == cmdsize

        f.seek(header_end)
        f.write(lc)
        f.seek(0)
        f.write(struct.pack("<IIIIIIII", magic, cputype, cpusubtype, filetype, ncmds + 1, sizeofcmds + cmdsize, flags, reserved))
        print(f"[Instagram] Injected LC_LOAD_DYLIB ({cmdsize} bytes, {free_space - cmdsize} bytes padding remaining): {DYLIB_LOAD_PATH}")

if __name__ == "__main__":
    patch_fb_prism_theme()
    inject_lc_load_dylib()
