import assert from "node:assert/strict";
import { mkdtemp, readFile, rm, unlink } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

let storage: typeof import("./photo-storage");
let temp: string;

test.before(async () => {
  temp = await mkdtemp(path.join(tmpdir(), "meta-self-live-photo-"));
  const originalDirectory = process.cwd();
  try {
    process.chdir(temp);
    storage = await import("./photo-storage");
  } finally {
    process.chdir(originalDirectory);
  }
});

test.after(async () => {
  await rm(temp, { recursive: true, force: true });
});

function ftyp(major: string, ...compatible: string[]) {
  const header = Buffer.alloc(4);
  header.writeUInt32BE(16 + compatible.length * 4);
  return Buffer.concat([header, Buffer.from("ftyp" + major), Buffer.alloc(4), Buffer.from(compatible.join(""))]);
}

test("identifies only JPEG/HEIC stills and QuickTime videos for Live Photos", () => {
  const { liveStillKind, isLiveVideo } = storage;
  assert.equal(liveStillKind(Buffer.from([0xff, 0xd8, 0xff, 0xe0])), "jpeg");
  assert.equal(liveStillKind(ftyp("heic")), "heic");
  assert.equal(liveStillKind(ftyp("mif1", "heix")), "heic");
  assert.equal(liveStillKind(ftyp("mif1", "avif")), null);
  assert.equal(liveStillKind(ftyp("heic").subarray(0, 12)), null);
  assert.equal(isLiveVideo(ftyp("qt  ")), true);
  assert.equal(isLiveVideo(ftyp("isom", "mp42")), false);
  assert.equal(isLiveVideo(Buffer.from("<?xml ftypqt  ")), false);
});

test("stores and removes a Live Photo pair beside its ordinary poster", async () => {
  const { photoFile, readLivePhotoFiles, removeRelationPhotoFiles, writeRelationPhotoFiles } = storage;
  const photo = "5ddf1761-4f54-4994-a281-5d76c4977d0c.jpg";
  const poster = Buffer.from([0xff, 0xd8, 0xff, 0xe0]);
  const still = ftyp("heic");
  const video = ftyp("qt  ");

  await writeRelationPhotoFiles(photo, poster, { kind: "heic", still, video });
  assert.deepEqual(await readFile(photoFile(photo)), poster);
  const { pair } = await readLivePhotoFiles(photo);
  assert.ok(pair);
  assert.equal(pair.kind, "heic");
  assert.deepEqual(await readFile(pair.still), still);
  assert.deepEqual(await readFile(pair.video), video);

  await assert.rejects(writeRelationPhotoFiles(photo, poster), { code: "EEXIST" });
  assert.deepEqual(await readFile(pair.still), still);
  await unlink(pair.video);
  assert.deepEqual(await readLivePhotoFiles(photo), { exists: true, pair: null });
  await removeRelationPhotoFiles(photo);
  assert.deepEqual(await readLivePhotoFiles(photo), { exists: false, pair: null });
  await assert.rejects(readFile(photoFile(photo)), { code: "ENOENT" });
});
