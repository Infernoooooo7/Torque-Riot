#!/usr/bin/env python3
"""Fetch CC0 assets by slug and record them in assets/licenses.json (SPEC §11).

Usage: python3 tools/fetch_assets.py --manifest assets/manifest.json [--res 1k] [--dry-run]

Manifest: {"items": [{"source": "polyhaven"|"ambientcg", "slug": str, "kind": "hdri"|"material", "res": "1k",
                                                         "maps": {"albedo": "4k"}}
                     | {"source": "googlefonts", "kind": "font", "slug": dir, "name": str, "files": [ttf]}]}
Downloads go to *.part first and are renamed only after size/md5 checks pass, so an interrupted
run never leaves a file that counts as present. Existing files are skipped.
Stdlib only.
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import re
import sys
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path
from typing import Callable

USER_AGENT = "TorqueRiot-assetfetch/1.0"
POLYHAVEN_API = "https://api.polyhaven.com"
AMBIENTCG_API = "https://ambientcg.com/api/v3/assets"
GOOGLE_FONTS_RAW = "https://raw.githubusercontent.com/google/fonts/main/ofl"
CHUNK = 1 << 16
# ambientCG map suffix -> our map name. NormalGL is the OpenGL convention Godot expects.
POLYHAVEN_MAPS = {"Diffuse": "albedo", "nor_gl": "normal", "Rough": "roughness", "AO": "ao"}
AMBIENTCG_MAPS = {"Color": "albedo", "NormalGL": "normal", "Roughness": "roughness", "AmbientOcclusion": "ao"}
AMBIENTCG_OPTIONAL = {"ao"}


class FetchError(RuntimeError):
    pass


def _md5_file(path: Path) -> str:
    h = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(CHUNK), b""):
            h.update(chunk)
    return h.hexdigest()


class Fetcher:
    def __init__(self, root: Path, opener: Callable = urllib.request.urlopen, today: str | None = None,
                 dry_run: bool = False):
        self.root = Path(root)
        self.opener = opener
        self.today = today or datetime.date.today().isoformat()
        self.dry_run = dry_run
        self.downloaded = 0
        self._downloaded_at_item_start = 0
        self.ledger_path = self.root / "assets" / "licenses.json"

    # ---------- HTTP ----------
    def _request(self, url: str) -> urllib.request.Request:
        return urllib.request.Request(url, headers={"User-Agent": USER_AGENT})

    def get_json(self, url: str) -> dict:
        with self.opener(self._request(url), timeout=60) as resp:
            return json.loads(resp.read().decode("utf-8"))

    def download(self, url: str, dest: Path, size: int | None = None, md5: str | None = None) -> bool:
        """Download url to dest unless it already exists. Returns True if a download happened."""
        if dest.exists() and (size is None or dest.stat().st_size == size) and \
                (md5 is None or _md5_file(dest) == md5):
            return False
        if self.dry_run:
            print(f"[dry-run] would download {url} -> {dest}")
            return False
        dest.parent.mkdir(parents=True, exist_ok=True)
        part = dest.with_name(dest.name + ".part")
        digest = hashlib.md5()
        written = 0
        try:
            with self.opener(self._request(url), timeout=120) as resp, open(part, "wb") as out:
                while True:
                    chunk = resp.read(CHUNK)
                    if not chunk:
                        break
                    out.write(chunk)
                    digest.update(chunk)
                    written += len(chunk)
            if size is not None and written != size:
                raise FetchError(f"{url}: size {written} != expected {size}")
            if md5 is not None and digest.hexdigest() != md5:
                raise FetchError(f"{url}: md5 {digest.hexdigest()} != expected {md5}")
            part.replace(dest)
        except BaseException:
            part.unlink(missing_ok=True)
            self._remove_empty_dirs(dest.parent)
            raise
        self.downloaded += 1
        print(f"downloaded {dest.relative_to(self.root)} ({written} bytes)")
        return True

    def _remove_empty_dirs(self, d: Path) -> None:
        assets = self.root / "assets"
        while d != assets and d.is_dir() and not any(d.iterdir()):
            d.rmdir()
            d = d.parent

    # ---------- ledger ----------
    def _load_ledger(self) -> dict:
        if self.ledger_path.exists():
            return json.loads(self.ledger_path.read_text())
        return {"entries": []}

    def upsert_entry(self, entry: dict) -> None:
        if self.dry_run:
            return
        data = self._load_ledger()
        old = next((e for e in data["entries"] if e.get("path") == entry["path"]), None)
        if old is not None and self.downloaded == self._downloaded_at_item_start:
            entry = {**entry, "date_fetched": old.get("date_fetched", entry["date_fetched"])}
        entries = [e for e in data["entries"] if e.get("path") != entry["path"]]
        entries.append(entry)
        entries.sort(key=lambda e: e["path"])
        data["entries"] = entries
        tmp = self.ledger_path.with_name(self.ledger_path.name + ".tmp")
        tmp.write_text(json.dumps(data, indent=2) + "\n")
        tmp.replace(self.ledger_path)

    # ---------- sources ----------
    def fetch(self, item: dict) -> None:
        self._downloaded_at_item_start = self.downloaded
        source, kind = item["source"], item["kind"]
        res = item.get("res", "1k").lower()
        if source == "polyhaven" and kind == "hdri":
            self.fetch_polyhaven_hdri(item["slug"], res)
        elif source == "polyhaven" and kind == "material":
            self.fetch_polyhaven_texture(item["slug"], res, item.get("maps", {}))
        elif source == "polyhaven" and kind == "model":
            self.fetch_polyhaven_model(item["slug"], res)
        elif source == "ambientcg" and kind == "material":
            self.fetch_ambientcg_material(item["slug"], res)
        elif source == "googlefonts" and kind == "font":
            self.fetch_google_font(item["slug"], item["name"], item["files"])
        else:
            raise FetchError(f"unsupported source/kind: {source}/{kind}")

    def fetch_google_font(self, slug: str, name: str, files: list) -> None:
        """OFL fonts from the google/fonts repository: the font files plus their OFL.txt."""
        q = urllib.parse.quote(slug)
        out_dir = self.root / "assets" / "fonts" / slug
        for fname in list(files) + ["OFL.txt"]:
            self.download(f"{GOOGLE_FONTS_RAW}/{q}/{urllib.parse.quote(fname)}", out_dir / fname)
        author = name
        ofl = out_dir / "OFL.txt"
        if ofl.exists():
            first = ofl.read_text(errors="replace").splitlines()[0] if ofl.stat().st_size else ""
            m = re.search(r"Copyright\s+(?:\(c\)\s*)?[\d,\s-]*(.+?)(?:\s*\(.*)?$", first)
            if m:
                author = m.group(1).strip().rstrip(".")
        self.upsert_entry({
            "path": f"assets/fonts/{slug}/",
            "name": name,
            "source": "Google Fonts",
            "url": f"https://github.com/google/fonts/tree/main/ofl/{slug}",
            "author": author,
            "license": "OFL-1.1",
            "date_fetched": self.today,
            "modifications": "none",
        })

    def fetch_polyhaven_hdri(self, slug: str, res: str) -> None:
        q = urllib.parse.quote(slug)
        files = self.get_json(f"{POLYHAVEN_API}/files/{q}")
        try:
            f = files["hdri"][res]["hdr"]
        except KeyError as exc:
            raise FetchError(f"polyhaven {slug}: no {res} hdr") from exc
        info = self.get_json(f"{POLYHAVEN_API}/info/{q}")
        rel = Path("assets") / "hdri" / f"{slug}_{res}.hdr"
        self.download(f["url"], self.root / rel, f.get("size"), f.get("md5"))
        self.upsert_entry({
            "path": rel.as_posix(),
            "name": info.get("name", slug),
            "source": "Poly Haven",
            "url": f"https://polyhaven.com/a/{slug}",
            "author": ", ".join(info.get("authors", {}).keys()) or "Poly Haven",
            "license": "CC0-1.0",
            "date_fetched": self.today,
            "modifications": "none",
        })

    def fetch_polyhaven_texture(self, slug: str, res: str, maps: dict) -> None:
        """`maps`: a resolution of its own for a map, {"albedo": "4k"}; the others take `res`."""
        q = urllib.parse.quote(slug)
        files = self.get_json(f"{POLYHAVEN_API}/files/{q}")
        info = self.get_json(f"{POLYHAVEN_API}/info/{q}")
        out_dir = self.root / "assets" / "textures" / slug
        for key, name in POLYHAVEN_MAPS.items():
            try:
                f = files[key][maps.get(name, res)]["jpg"]
            except KeyError as exc:
                raise FetchError(f"polyhaven {slug}: no {maps.get(name, res)} jpg for {key}") from exc
            self.download(f["url"], out_dir / f"{slug}_{name}.jpg", f.get("size"), f.get("md5"))
        self.upsert_entry({
            "path": f"assets/textures/{slug}/",
            "name": info.get("name", slug),
            "source": "Poly Haven",
            "url": f"https://polyhaven.com/a/{slug}",
            "author": ", ".join(info.get("authors", {}).keys()) or "Poly Haven",
            "license": "CC0-1.0",
            "date_fetched": self.today,
            "modifications": "maps renamed (Diffuse->albedo, nor_gl->normal, Rough->roughness, AO->ao)",
        })

    def fetch_polyhaven_model(self, slug: str, res: str) -> None:
        """A photo-scanned CC0 model: the glTF, its .bin and its textures, paths kept as in the glTF."""
        q = urllib.parse.quote(slug)
        files = self.get_json(f"{POLYHAVEN_API}/files/{q}")
        try:
            g = files["gltf"][res]["gltf"]
        except KeyError as exc:
            raise FetchError(f"polyhaven {slug}: no {res} gltf") from exc
        info = self.get_json(f"{POLYHAVEN_API}/info/{q}")
        out_dir = self.root / "assets" / "models" / slug
        self.download(g["url"], out_dir / f"{slug}_{res}.gltf", g.get("size"), g.get("md5"))
        for rel, f in g.get("include", {}).items():
            if ".." in Path(rel).parts or Path(rel).is_absolute():
                raise FetchError(f"polyhaven {slug}: unsafe include path {rel}")
            self.download(f["url"], out_dir / rel, f.get("size"), f.get("md5"))
        self.upsert_entry({
            "path": f"assets/models/{slug}/",
            "name": info.get("name", slug),
            "source": "Poly Haven",
            "url": f"https://polyhaven.com/a/{slug}",
            "author": ", ".join(info.get("authors", {}).keys()) or "Poly Haven",
            "license": "CC0-1.0",
            "date_fetched": self.today,
            "modifications": "none (glTF as published)",
        })

    def fetch_ambientcg_material(self, slug: str, res: str) -> None:
        api = f"{AMBIENTCG_API}?id={urllib.parse.quote(slug)}&include=downloads"
        assets = self.get_json(api).get("assets", [])
        asset = next((a for a in assets if a.get("id", "").lower() == slug.lower()), None)
        if asset is None:
            raise FetchError(f"ambientcg {slug}: not found")
        want = f"{res.upper()}-JPG"
        dl = next((d for d in asset.get("downloads", []) if d.get("attributes") == want), None)
        if dl is None:
            raise FetchError(f"ambientcg {slug}: no {want} download")
        out_dir = self.root / "assets" / "textures" / slug
        targets = {name: out_dir / f"{slug}_{name}.jpg" for name in AMBIENTCG_MAPS.values()}
        required = [t for n, t in targets.items() if n not in AMBIENTCG_OPTIONAL]
        if not all(t.exists() for t in required):
            zip_path = self.root / "assets" / "raw" / f"{slug}_{want}.zip"
            self.download(dl["url"], zip_path, dl.get("size"))
            if not self.dry_run:
                self._extract_maps(zip_path, targets)
        has_ao = targets["ao"].exists()
        self.upsert_entry({
            "path": f"assets/textures/{slug}/",
            "name": slug,
            "source": "ambientCG",
            "url": f"https://ambientcg.com/view?id={slug}",
            "author": "Lennart Demes (ambientCG)",
            "license": "CC0-1.0",
            "date_fetched": self.today,
            "modifications": "maps renamed (Color->albedo, NormalGL->normal, Roughness, AmbientOcclusion->ao); others dropped"
                             + ("" if has_ao else "; no AO map in source"),
        })

    def _extract_maps(self, zip_path: Path, targets: dict) -> None:
        """Extract all wanted maps or none: required maps missing -> nothing is written."""
        found = {}
        with zipfile.ZipFile(zip_path) as z:
            for member in z.namelist():
                stem = Path(member).stem
                for suffix, name in AMBIENTCG_MAPS.items():
                    if stem.endswith("_" + suffix):
                        found[name] = z.read(member)
        missing = [n for n in targets if n not in found and n not in AMBIENTCG_OPTIONAL]
        if missing:
            raise FetchError(f"{zip_path.name}: missing maps {missing}")
        for name, data in found.items():
            dest = targets[name]
            dest.parent.mkdir(parents=True, exist_ok=True)
            part = dest.with_name(dest.name + ".part")
            part.write_bytes(data)
            part.replace(dest)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--manifest", default="assets/manifest.json")
    ap.add_argument("--res", help="override resolution for every item (e.g. 1k, 2k)")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args(argv)
    root = Path(__file__).resolve().parents[1]
    manifest = json.loads((root / args.manifest).read_text())
    fetcher = Fetcher(root, dry_run=args.dry_run)
    for item in manifest["items"]:
        if args.res:
            item = {**item, "res": args.res}
        fetcher.fetch(item)
    print(f"done: {fetcher.downloaded} file(s) downloaded")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
