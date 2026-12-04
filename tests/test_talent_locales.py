"""Guard translated talent transfer actions and Lua format parameters."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / 'CharNotes'
PATTERN = re.compile(r'^\s*(TRANSFER_\w+)\s*=\s*(.*)$', re.MULTILINE)
FORMATS = re.compile(r'%(?:\d+\$)?[-+0 #]*\d*(?:\.\d+)?[disf]')


class TalentLocaleTests(unittest.TestCase):
    def test_all_supported_locales_define_transfer_text(self):
        """Verify that all supported locales define transfer text."""
        base = (ROOT / 'Strings.lua').read_text(encoding='utf-8')
        keys = set(PATTERN.findall(base))
        names = {name for name, unused_translation in keys}
        self.assertIn('TRANSFER_REASON_CHOICE', names)
        self.assertIn('TRANSFER_CONFIRM', names)
        self.assertIn('TRANSFER_SUBMITTED', names)
        for path in sorted((ROOT / 'Locales').glob('*.lua')):
            with self.subTest(locale=path.name):
                local = dict(PATTERN.findall(path.read_text(encoding='utf-8')))
                self.assertEqual(names, set(local), 'missing/extra talent transfer localization keys')
                for name, line in keys:
                    self.assertEqual(FORMATS.findall(line.split('deDE =')[0]), FORMATS.findall(local[name]),
                                     'Lua format placeholders differ in ' + name)

    def test_talent_transfer_never_commits_for_the_player(self):
        """Verify that talent transfer never commits for the player."""
        apply = (ROOT / 'TalentApply.lua').read_text(encoding='utf-8')
        self.assertNotIn('C_ClassTalents.CommitConfig(', apply)
        self.assertIn("return true, 'staged'", apply)
        self.assertIn("'TALENT_POINTS_STAGED'", apply)
        messages = (ROOT / 'Strings.lua').read_text(encoding='utf-8')
        self.assertIn('not applied', messages)
        self.assertIn('nicht angewendet', messages)
