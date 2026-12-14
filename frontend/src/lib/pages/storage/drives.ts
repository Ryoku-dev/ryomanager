import type { main } from "../../../../wailsjs/go/models";

export const MiB = 1024 ** 2;
export const GiB = 1024 ** 3;

export const filesystems: Record<string, { label: string; help: string; name: number }> = {
  ext4: { label: "Linux (ext4)", help: "Fast and dependable. Windows and macOS cannot read it.", name: 16 },
  btrfs: { label: "Linux with snapshots (Btrfs)", help: "Compression and snapshots, and it resizes while in use.", name: 255 },
  ntfs: { label: "Windows (NTFS)", help: "Shared with Windows. Keeps large files.", name: 32 },
  exfat: { label: "Any computer (exFAT)", help: "Best for USB drives. It cannot change size later.", name: 11 },
  vfat: { label: "Older devices (FAT32)", help: "Cameras, consoles and boot media. Files stay under 4 GB.", name: 11 },
  xfs: { label: "Linux, large files (XFS)", help: "It can grow later but never shrink.", name: 12 },
  f2fs: { label: "Linux, flash storage (F2FS)", help: "For memory cards. It can grow later but never shrink.", name: 255 },
};

const kinds: Record<string, string> = {
  free: "Unallocated",
  swap: "Swap",
  locked: "Encrypted",
  member: "Part of a larger volume",
  container: "Extended area",
  raw: "No file system",
};

/** "Games (E:)", the way the drive shows in Files too. */
export function regionName(region: main.Region): string {
  if (region.kind === "free") return kinds.free;
  const mounts = region.mounts ?? [];
  const name =
    region.label || (mounts.includes("/") ? "Ryoku" : "") || kinds[region.kind] || region.device || "Unnamed volume";
  return region.letter ? `${name} (${region.letter}:)` : name;
}

export function driveName(disk: main.Disk): string {
  return disk.name || disk.device;
}

/** Stays the same while a volume is renamed, resized or formatted. */
export const regionKey = (disk: main.Disk, region: main.Region) => disk.id + "@" + region.offset;
