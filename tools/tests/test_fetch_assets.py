"""Offline tests for tools/fetch_assets.py (M0-05). Run: python3 -I -m unittest discover -s tools/tests"""
import hashlib
import io
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import fetch_assets  # noqa: E402


class FakeOpener:
    """Maps URL -> bytes (or Exception). Records requests."""

    def __init__(self, routes):
        self.routes = routes
        self.calls = []

    def __call__(self, req, timeout=60):
        url = req.full_url if hasattr(req, "full_url") else req
        self.calls.append(url)
        body = self.routes[url]
        if isinstance(body, Exception):
            raise body
        return io.BytesIO(body)


class Truncating(io.BytesIO):
    def read(self, n=-1):
        data = super().read(n)
        if not data:
            raise ConnectionResetError("connection dropped")
        return data


def _zip_bytes(slug, maps=("Color", "NormalGL", "NormalDX", "Roughness", "AmbientOcclusion", "Displacement")):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        for suffix in maps:
            z.writestr(f"{slug}_1K-JPG_{suffix}.jpg", b"jpg-" + suffix.encode())
        z.writestr(f"{slug}.png", b"preview")
    return buf.getvalue()


HDR = b"#?RADIANCE fake hdr"
PH_FILES = "https://api.polyhaven.com/files/night_test"
PH_INFO = "https://api.polyhaven.com/info/night_test"
HDR_URL = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/night_test_1k.hdr"


def ph_routes(md5=None):
    return {
        PH_FILES: json.dumps({"hdri": {"1k": {"hdr": {"url": HDR_URL, "size": len(HDR),
                                                       "md5": md5 or hashlib.md5(HDR).hexdigest()}}}}).encode(),
        PH_INFO: json.dumps({"name": "Night Test", "authors": {"Jane Doe": "All"}}).encode(),
        HDR_URL: HDR,
    }


class FetchTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "assets").mkdir()
        (self.root / "assets" / "licenses.json").write_text(json.dumps({"entries": []}))

    def tearDown(self):
        self.tmp.cleanup()

    def ledger(self):
        return json.loads((self.root / "assets" / "licenses.json").read_text())["entries"]

    def test_hdri_downloaded_and_ledgered(self):
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(ph_routes()), today="2026-12-12")
        f.fetch({"source": "polyhaven", "slug": "night_test", "kind": "hdri", "res": "1k"})
        dest = self.root / "assets" / "hdri" / "night_test_1k.hdr"
        self.assertEqual(dest.read_bytes(), HDR)
        entries = self.ledger()
        self.assertEqual(len(entries), 1)
        e = entries[0]
        for key in ["path", "name", "source", "url", "author", "license", "date_fetched", "modifications"]:
            self.assertTrue(str(e.get(key, "")).strip(), key)
        self.assertEqual(e["path"], "assets/hdri/night_test_1k.hdr")
        self.assertEqual(e["author"], "Jane Doe")
        self.assertEqual(e["license"], "CC0-1.0")

    def test_skips_existing_file(self):
        opener = FakeOpener(ph_routes())
        f = fetch_assets.Fetcher(self.root, opener=opener, today="2026-12-12")
        item = {"source": "polyhaven", "slug": "night_test", "kind": "hdri", "res": "1k"}
        f.fetch(item)
        self.assertEqual(f.downloaded, 1)
        opener.calls.clear()
        f2 = fetch_assets.Fetcher(self.root, opener=opener, today="2026-12-12")
        f2.fetch(item)
        self.assertEqual(f2.downloaded, 0)
        self.assertNotIn(HDR_URL, opener.calls)
        self.assertEqual(len(self.ledger()), 1)

    def test_md5_mismatch_raises_and_leaves_no_file(self):
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(ph_routes(md5="0" * 32)), today="2026-12-12")
        with self.assertRaises(fetch_assets.FetchError):
            f.fetch({"source": "polyhaven", "slug": "night_test", "kind": "hdri", "res": "1k"})
        hdri_dir = self.root / "assets" / "hdri"
        self.assertEqual(list(hdri_dir.glob("*")) if hdri_dir.exists() else [], [])
        self.assertEqual(self.ledger(), [])

    def test_partial_download_not_kept(self):
        routes = ph_routes()
        opener = FakeOpener(routes)
        original = opener.__call__

        def flaky(req, timeout=60):
            url = req.full_url if hasattr(req, "full_url") else req
            if url == HDR_URL:
                return Truncating(HDR[:5])
            return original(req, timeout)

        f = fetch_assets.Fetcher(self.root, opener=flaky, today="2026-12-12")
        with self.assertRaises(Exception):
            f.fetch({"source": "polyhaven", "slug": "night_test", "kind": "hdri", "res": "1k"})
        hdri_dir = self.root / "assets" / "hdri"
        self.assertEqual(list(hdri_dir.glob("*")) if hdri_dir.exists() else [], [])

    def test_ambientcg_material_extracted_renamed_and_ledgered(self):
        slug = "Metal999"
        zip_url = f"https://ambientcg.com/get?file={slug}_1K-JPG.zip"
        data = _zip_bytes(slug)
        api = f"https://ambientcg.com/api/v3/assets?id={slug}&include=downloads"
        routes = {api: json.dumps({"assets": [{"id": slug, "downloads": [
            {"attributes": "1K-JPG", "extension": "zip", "url": zip_url, "size": len(data)}]}]}).encode(),
            zip_url: data}
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(routes), today="2026-12-12")
        f.fetch({"source": "ambientcg", "slug": slug, "kind": "material", "res": "1k"})
        out = self.root / "assets" / "textures" / slug
        names = sorted(p.name for p in out.iterdir())
        self.assertEqual(names, [f"{slug}_albedo.jpg", f"{slug}_ao.jpg", f"{slug}_normal.jpg",
                                 f"{slug}_roughness.jpg"])
        self.assertEqual((out / f"{slug}_normal.jpg").read_bytes(), b"jpg-NormalGL")
        e = self.ledger()[0]
        self.assertEqual(e["path"], f"assets/textures/{slug}/")
        self.assertEqual(e["license"], "CC0-1.0")
        self.assertIn("renamed", e["modifications"])

    def test_each_map_can_have_its_own_resolution(self):
        slug = "rock_test"
        files, routes = {}, {}
        for k in ("Diffuse", "nor_gl", "Rough", "AO"):
            for res in ("1k", "2k", "4k"):
                v = f"{k}{res}".encode()
                url = f"https://dl.polyhaven.org/{slug}_{k}_{res}.jpg"
                files.setdefault(k, {})[res] = {"jpg": {"url": url, "size": len(v), "md5": hashlib.md5(v).hexdigest()}}
                routes[url] = v
        routes[f"https://api.polyhaven.com/files/{slug}"] = json.dumps(files).encode()
        routes[f"https://api.polyhaven.com/info/{slug}"] = json.dumps({"name": "Rock", "authors": {"A": "All"}}).encode()
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(routes), today="2026-12-25")
        f.fetch({"source": "polyhaven", "slug": slug, "kind": "material", "res": "2k",
                 "maps": {"albedo": "4k", "ao": "1k", "roughness": "1k"}})
        out = self.root / "assets" / "textures" / slug
        self.assertEqual((out / f"{slug}_albedo.jpg").read_bytes(), b"Diffuse4k")
        self.assertEqual((out / f"{slug}_normal.jpg").read_bytes(), b"nor_gl2k")
        self.assertEqual((out / f"{slug}_ao.jpg").read_bytes(), b"AO1k")

    def test_polyhaven_texture_maps_downloaded_and_ledgered(self):
        slug = "rusty_test"
        maps = {"Diffuse": b"d", "nor_gl": b"n", "Rough": b"r", "AO": b"a", "nor_dx": b"x"}
        files = {k: {"1k": {"jpg": {"url": f"https://dl.polyhaven.org/{slug}_{k}_1k.jpg", "size": len(v),
                                     "md5": hashlib.md5(v).hexdigest()}}} for k, v in maps.items()}
        routes = {f"https://api.polyhaven.com/files/{slug}": json.dumps(files).encode(),
                  f"https://api.polyhaven.com/info/{slug}": json.dumps({"name": "Rusty Test", "authors": {"A B": "All"}}).encode()}
        for k, v in maps.items():
            routes[f"https://dl.polyhaven.org/{slug}_{k}_1k.jpg"] = v
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(routes), today="2026-12-12")
        f.fetch({"source": "polyhaven", "slug": slug, "kind": "material", "res": "1k"})
        out = self.root / "assets" / "textures" / slug
        self.assertEqual(sorted(p.name for p in out.iterdir()),
                         [f"{slug}_albedo.jpg", f"{slug}_ao.jpg", f"{slug}_normal.jpg", f"{slug}_roughness.jpg"])
        self.assertEqual((out / f"{slug}_normal.jpg").read_bytes(), b"n")
        e = self.ledger()[0]
        self.assertEqual(e["path"], f"assets/textures/{slug}/")
        self.assertEqual(e["author"], "A B")

    def test_date_fetched_preserved_when_skipped(self):
        item = {"source": "polyhaven", "slug": "night_test", "kind": "hdri", "res": "1k"}
        fetch_assets.Fetcher(self.root, opener=FakeOpener(ph_routes()), today="2026-12-12").fetch(item)
        fetch_assets.Fetcher(self.root, opener=FakeOpener(ph_routes()), today="2027-01-01").fetch(item)
        self.assertEqual(self.ledger()[0]["date_fetched"], "2026-12-12")

    def test_existing_file_with_wrong_md5_redownloaded(self):
        item = {"source": "polyhaven", "slug": "night_test", "kind": "hdri", "res": "1k"}
        fetch_assets.Fetcher(self.root, opener=FakeOpener(ph_routes()), today="2026-12-12").fetch(item)
        dest = self.root / "assets" / "hdri" / "night_test_1k.hdr"
        dest.write_bytes(b"X" * len(HDR))  # same size, corrupt content
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(ph_routes()), today="2026-12-12")
        f.fetch(item)
        self.assertEqual(f.downloaded, 1)
        self.assertEqual(dest.read_bytes(), HDR)

    def _acg_routes(self, slug, data):
        zip_url = f"https://ambientcg.com/get?file={slug}_1K-JPG.zip"
        api = f"https://ambientcg.com/api/v3/assets?id={slug}&include=downloads"
        return {api: json.dumps({"assets": [{"id": slug, "downloads": [
            {"attributes": "1K-JPG", "extension": "zip", "url": zip_url, "size": len(data)}]}]}).encode(),
            zip_url: data}

    def test_ambientcg_without_ao_is_ok(self):
        slug = "NoAO001"
        data = _zip_bytes(slug, maps=("Color", "NormalGL", "Roughness"))
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(self._acg_routes(slug, data)), today="2026-12-12")
        f.fetch({"source": "ambientcg", "slug": slug, "kind": "material", "res": "1k"})
        out = self.root / "assets" / "textures" / slug
        self.assertEqual(len(list(out.iterdir())), 3)
        self.assertIn("no AO", self.ledger()[0]["modifications"])

    def test_ambientcg_missing_required_map_leaves_nothing(self):
        slug = "NoNormal001"
        data = _zip_bytes(slug, maps=("Color", "Roughness", "AmbientOcclusion"))
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(self._acg_routes(slug, data)), today="2026-12-12")
        with self.assertRaises(fetch_assets.FetchError):
            f.fetch({"source": "ambientcg", "slug": slug, "kind": "material", "res": "1k"})
        out = self.root / "assets" / "textures" / slug
        self.assertFalse(out.exists() and any(out.iterdir()))
        self.assertEqual(self.ledger(), [])


if __name__ == "__main__":
    unittest.main()


GF = "https://raw.githubusercontent.com/google/fonts/main/ofl/testsans"


class GoogleFontsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "assets").mkdir()
        (self.root / "assets" / "licenses.json").write_text(json.dumps({"entries": []}))

    def tearDown(self):
        self.tmp.cleanup()

    def test_polyhaven_model_gltf_bin_and_textures_downloaded_and_ledgered(self):
        slug = "test_barrier"
        files_url = f"https://api.polyhaven.com/files/{slug}"
        info_url = f"https://api.polyhaven.com/info/{slug}"
        base = f"https://dl.polyhaven.org/file/ph-assets/Models/gltf/2k/{slug}/"
        gltf, binf, tex = b'{"asset": {}}', b"BIN", b"JPG"
        routes = {
            files_url: json.dumps({"gltf": {"2k": {"gltf": {
                "url": base + f"{slug}_2k.gltf", "size": len(gltf), "md5": hashlib.md5(gltf).hexdigest(),
                "include": {
                    f"{slug}.bin": {"url": base + f"{slug}.bin", "size": len(binf), "md5": hashlib.md5(binf).hexdigest()},
                    f"textures/{slug}_diff_2k.jpg": {"url": base + f"textures/{slug}_diff_2k.jpg", "size": len(tex),
                                                     "md5": hashlib.md5(tex).hexdigest()},
                }}}}}).encode(),
            info_url: json.dumps({"name": "Test Barrier", "authors": {"Scan Person": "All"}}).encode(),
            base + f"{slug}_2k.gltf": gltf,
            base + f"{slug}.bin": binf,
            base + f"textures/{slug}_diff_2k.jpg": tex,
        }
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(routes), today="2026-12-15")
        f.fetch({"source": "polyhaven", "slug": slug, "kind": "model", "res": "2k"})
        out = self.root / "assets" / "models" / slug
        self.assertEqual((out / f"{slug}_2k.gltf").read_bytes(), gltf)
        self.assertEqual((out / f"{slug}.bin").read_bytes(), binf)
        self.assertEqual((out / "textures" / f"{slug}_diff_2k.jpg").read_bytes(), tex)
        led = json.loads((self.root / "assets" / "licenses.json").read_text())
        entries = led["entries"] if isinstance(led, dict) and "entries" in led else led
        e = next(x for x in (entries if isinstance(entries, list) else entries.values()) if x["path"] == f"assets/models/{slug}/")
        self.assertEqual(e["license"], "CC0-1.0")
        self.assertEqual(e["author"], "Scan Person")

    def test_font_and_license_downloaded_and_ledgered(self):
        routes = {f"{GF}/TestSans-Regular.ttf": b"ttf-bytes", f"{GF}/OFL.txt": b"Copyright 2020 The Test Sans Authors\nOFL"}
        f = fetch_assets.Fetcher(self.root, opener=FakeOpener(routes), today="2026-12-13")
        f.fetch({"source": "googlefonts", "kind": "font", "slug": "testsans", "name": "Test Sans",
                 "files": ["TestSans-Regular.ttf"]})
        d = self.root / "assets" / "fonts" / "testsans"
        self.assertEqual((d / "TestSans-Regular.ttf").read_bytes(), b"ttf-bytes")
        self.assertTrue((d / "OFL.txt").exists())
        e = json.loads((self.root / "assets" / "licenses.json").read_text())["entries"][0]
        self.assertEqual(e["path"], "assets/fonts/testsans/")
        self.assertEqual(e["license"], "OFL-1.1")
        self.assertEqual(e["author"], "The Test Sans Authors")
        self.assertEqual(e["source"], "Google Fonts")
