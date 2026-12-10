"""Unit tests for Bing Dynamic Wallpapers core engine and deduplication logic."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import os
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

BIN_PATH = Path(__file__).resolve().parent.parent / "bin" / "plasma-bing-wallpapers"
LOADER = importlib.machinery.SourceFileLoader("bing_wallpapers_mod", str(BIN_PATH))
SPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)
assert SPEC is not None
bw = importlib.util.module_from_spec(SPEC)
LOADER.exec_module(bw)

FAKE_JPEG_A = b"\xff\xd8\xff\xe0" + b"A" * 12_000
FAKE_JPEG_B = b"\xff\xd8\xff\xe0" + b"B" * 12_000
FAKE_JPEG_C = b"\xff\xd8\xff\xe0" + b"C" * 12_000


class TestCanonicalIdAndMetadata(unittest.TestCase):
    def test_cross_market_same_canonical_id(self) -> None:
        pl_id = bw.canonical_photo_id("/th?id=OHR.CheshireDeer_ROW9157355390", "aaa")
        jp_id = bw.canonical_photo_id("/th?id=OHR.CheshireDeer_JA-JP8082534450", "bbb")
        us_id = bw.canonical_photo_id("/th?id=OHR.CheshireDeer_EN-US1234567890", "ccc")
        self.assertEqual(pl_id, "OHR.CheshireDeer")
        self.assertEqual(pl_id, jp_id)
        self.assertEqual(pl_id, us_id)

    def test_parse_row_info_title(self) -> None:
        title, author = bw.parse_copyright_and_title(
            "Info",
            "Fallow deer at dawn, Cheshire, England (© Ben Hall/Nature Picture Library)",
        )
        self.assertEqual(title, "Fallow deer at dawn, Cheshire, England")
        self.assertEqual(author, "© Ben Hall/Nature Picture Library")

    def test_parse_explicit_title(self) -> None:
        title, author = bw.parse_copyright_and_title(
            "Northern Lights",
            "Snow forest under aurora, Lapland (© Photographer/Agency)",
        )
        self.assertEqual(title, "Northern Lights")
        self.assertEqual(author, "© Photographer/Agency")


class TestUniqueSelection(unittest.TestCase):
    def _make_pool(self, names: list[str], market: str = "pl-PL") -> list[dict[str, str]]:
        return [
            {
                "canonical_id": f"OHR.{name}",
                "urlbase": f"/th?id=OHR.{name}_{market.upper()}12345",
                "hsh": f"hsh_{name}_{market}",
                "startdate": f"2026120{i}",
                "market": market,
                "title": name,
                "author": "Author",
                "copyright": f"{name} (© Author)",
                "info_url": "",
            }
            for i, name in enumerate(names)
        ]

    def test_desktop_selection_deduplicates_pool(self) -> None:
        pool = self._make_pool(["Deer", "Deer", "Apollo", "Lapland"])
        chosen = bw.select_unique_desktop_items(pool, 3, shuffle=False)
        self.assertEqual([c["canonical_id"] for c in chosen], ["OHR.Deer", "OHR.Apollo", "OHR.Lapland"])

    def test_shuffle_avoids_current_wallpapers(self) -> None:
        pool = self._make_pool(["A", "B", "C", "D", "E"])
        chosen = bw.select_unique_desktop_items(pool, 2, shuffle=True, avoid_ids={"OHR.A", "OHR.B"})
        chosen_ids = {c["canonical_id"] for c in chosen}
        self.assertEqual(len(chosen_ids), 2)
        self.assertTrue(chosen_ids.isdisjoint({"OHR.A", "OHR.B"}))

    def test_lock_screen_never_duplicates_desktops(self) -> None:
        jp_pool = self._make_pool(["Deer", "Apollo", "Lapland", "Danube"], market="ja-JP")
        excluded = {"OHR.Deer", "OHR.Apollo", "OHR.Lapland"}
        chosen = bw.select_unique_lock_item(jp_pool, excluded_ids=excluded)
        self.assertIsNotNone(chosen)
        assert chosen is not None
        self.assertEqual(chosen["canonical_id"], "OHR.Danube")


class TestDeduplicatedCachingAndCleanup(unittest.TestCase):
    def test_cache_reuse_and_sha256_dedup(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            data_dir = Path(tmp)
            state = bw.load_state(data_dir)
            item1 = {
                "canonical_id": "OHR.Deer",
                "urlbase": "/th?id=OHR.Deer_ROW111",
                "hsh": "111",
                "startdate": "20261210",
                "market": "pl-PL",
                "title": "Deer",
                "author": "A",
                "copyright": "Deer",
                "info_url": "",
            }
            item2_same_bytes = {
                **item1,
                "canonical_id": "OHR.DeerAltAlias",
                "urlbase": "/th?id=OHR.DeerAltAlias_JA-JP222",
                "market": "ja-JP",
            }

            with mock.patch.object(bw, "http_get_bytes", return_value=FAKE_JPEG_A) as mock_get:
                rec1 = bw.ensure_image_cached(item1, "UHD", state, data_dir=data_dir, quiet=True)
                self.assertFalse(rec1["reused"])
                self.assertEqual(mock_get.call_count, 1)

                # Calling again for the same canonical_id must NOT hit the network
                rec1_again = bw.ensure_image_cached(item1, "UHD", state, data_dir=data_dir, quiet=True)
                self.assertTrue(rec1_again["reused"])
                self.assertEqual(mock_get.call_count, 1)
                self.assertEqual(rec1_again["path"], rec1["path"])

                # A different canonical_id returning identical bytes must deduplicate to the same file
                rec2 = bw.ensure_image_cached(item2_same_bytes, "UHD", state, data_dir=data_dir, quiet=True)
                self.assertTrue(rec2["reused"])
                self.assertEqual(rec2["path"], rec1["path"])

            stats = bw.cache_stats(data_dir)
            self.assertEqual(stats["total_files"], 1)
            self.assertEqual(stats["unique_images"], 1)
            self.assertEqual(stats["duplicate_files"], 0)

    def test_cleanup_removes_legacy_and_dupes_but_preserves_active(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            data_dir = Path(tmp)
            img_dir = bw.images_dir(data_dir)
            img_dir.mkdir(parents=True, exist_ok=True)

            # Create legacy duplicates at root
            (data_dir / "bing-2026-12-09-desk1.jpg").write_bytes(FAKE_JPEG_A)
            (data_dir / "bing-2026-12-10-desk2.jpg").write_bytes(FAKE_JPEG_A)

            # Create active canonical image, a duplicate copy, and an expired unused image
            active_file = img_dir / "OHR.Active_UHD.jpg"
            active_file.write_bytes(FAKE_JPEG_A)

            dupe_file = img_dir / "OHR.DuplicateCopy_UHD.jpg"
            dupe_file.write_bytes(FAKE_JPEG_A)

            old_file = img_dir / "OHR.ExpiredOld_UHD.jpg"
            old_file.write_bytes(FAKE_JPEG_B)
            old_ts = time.time() - (30 * 86400)
            os.utime(old_file, (old_ts, old_ts))

            fresh_unused = img_dir / "OHR.FreshUnused_UHD.jpg"
            fresh_unused.write_bytes(FAKE_JPEG_C)

            state = bw.load_state(data_dir)
            state["current"]["desktops"] = [{"path": str(active_file)}]

            res = bw.cleanup_cache(state, keep_days=14, data_dir=data_dir, quiet=True)
            self.assertEqual(res["removed_legacy"], 2)
            self.assertEqual(res["removed_duplicates"], 1)
            self.assertEqual(res["removed_expired"], 1)
            self.assertTrue(active_file.exists())
            self.assertTrue(fresh_unused.exists())
            self.assertFalse(dupe_file.exists())
            self.assertFalse(old_file.exists())


if __name__ == "__main__":
    unittest.main()
