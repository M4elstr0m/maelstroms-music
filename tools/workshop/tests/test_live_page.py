import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import live_page
import sources

WORKSHOP_TXT = "version=1\nid=42\ntitle=T\ndescription=a\ndescription=\ndescription=b\ntags=Audio\nvisibility=public\n"


class LivePageTest(unittest.TestCase):
    def test_the_published_description_carries_the_lines_the_game_appends(self):
        self.assertEqual(sources.published_description(WORKSHOP_TXT, "mod"), "a\n\nb\n\nWorkshop ID: 42\nMod ID: mod")

    def test_a_published_page_is_recognised_whatever_its_line_endings(self):
        published = [sources.published_description(WORKSHOP_TXT, "mod")]
        self.assertTrue(live_page.is_ours("a\r\n\r\nb\r\n\r\nWorkshop ID: 42\r\nMod ID: mod\r\n", published))

    def test_a_page_edited_by_hand_is_not_recognised(self):
        published = [sources.published_description(WORKSHOP_TXT, "mod")]
        self.assertFalse(live_page.is_ours("a\nDiscord\nb\n\nWorkshop ID: 42\nMod ID: mod", published))


if __name__ == "__main__":
    unittest.main()
