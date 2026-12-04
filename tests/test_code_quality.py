"""Regression tests for the structural code-quality gate."""

import contextlib
import io
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "scripts"))
from check_code_quality import check_repository, inspect_lua, inspect_python


class CodeQualityTests(unittest.TestCase):
    """Verify that violations fail and valid Lua/Python constructs remain accepted."""

    def test_numeric_loop_counter_is_the_only_single_letter_exception(self):
        """Accept a numeric for counter, but reject local and generic-for names."""
        source = "for i = 1, 10 do print(i) end\nlocal f = 1\nfor k, value in pairs(records) do print(value) end"
        issues = inspect_lua(source)
        self.assertEqual([(issue.line, issue.rule) for issue in issues], [(2, "NAME"), (3, "NAME")])

    def test_no_vague_abbreviations(self):
        """Reject documented vague aliases while preserving meaningful names."""
        issues = inspect_lua("local cfg, chatFrame = {}, {}")
        self.assertEqual(len(issues), 1)
        self.assertIn("cfg", issues[0].message)

    def test_documented_method_and_variadic_callback(self):
        """Accept implicit self, explicit parameters, variadic parameters and return contracts."""
        source = '''--- Return the supplied character name.
---@param characterName string Readable character name.
---@param ... any Additional client arguments.
---@return string characterName Original character name.
function CN:Resolve(characterName, ...)
    return characterName
end
RegisterCallback(
    --- Notify listeners without changing the saved note.
    ---@param eventName string Event identifier.
    function(eventName) print(eventName) end)'''
        self.assertEqual(inspect_lua(source), [])

    def test_missing_and_stale_parameter_docs(self):
        """Detect missing or outdated documentation even for anonymous functions."""
        source = '''--- Process the supplied event.
---@param oldName string Outdated name.
---@return string
local handler = function(eventName) return eventName end'''
        issues = inspect_lua(source)
        self.assertEqual({issue.rule for issue in issues}, {"PARAM", "RETURN"})
        self.assertTrue(any("oldName" in issue.message for issue in issues))
        self.assertTrue(any("eventName" in issue.message for issue in issues))

    def test_undocumented_function_and_short_parameter(self):
        """Require a purpose, readable parameters and a return contract."""
        issues = inspect_lua("local function helper(f) return f end")
        self.assertEqual({issue.rule for issue in issues}, {"NAME", "DOC", "PARAM", "RETURN"})

    def test_comments_strings_and_stable_table_keys(self):
        """Do not mistake long comments, string literals or existing field names for declarations."""
        source = '''--[==[ local f; function x(y) return y end ]==]
local message = "local f; function x(y) end"
local longMessage = [=[ function x(y) end ]=]
local color = {r=1, g=1, b=1}
--- Read the color component.
---@return number component Red channel value.
function color:GetRed() return color.r end'''
        self.assertEqual(inspect_lua(source), [])

    def test_nested_function_return_is_not_attributed_to_parent(self):
        """Require return documentation on the inner function only."""
        source = '''--- Register an internal callback.
local function registerHandler()
    RegisterCallback(
        --- Return the selected note.
        function() return selectedNote end)
end'''
        issues = inspect_lua(source)
        self.assertEqual([(issue.line, issue.rule) for issue in issues], [(5, "RETURN")])

    def test_python_docstrings_and_identifiers(self):
        """Check tooling source through Python's native AST rather than regex."""
        self.assertEqual(inspect_python('def helper(player_name):\n    """Read the player name."""\n    return player_name\n'), [])
        issues = inspect_python('def helper(f):\n    x = f\n    return x\n')
        self.assertEqual([issue.rule for issue in issues], ["DOC", "NAME", "NAME"])

    def test_repository_gate_detects_mirror_drift(self):
        """Fail a source copy whose root runtime mirror differs from CharNotes."""
        with tempfile.TemporaryDirectory() as temporary_directory:
            repository = pathlib.Path(temporary_directory)
            (repository / "CharNotes").mkdir()
            (repository / "CharNotes" / "Core.lua").write_text("local playerName = 'remote'", encoding="utf-8")
            (repository / "Core.lua").write_text("local playerName = 'local'", encoding="utf-8")
            for relative_path in ("CharNotes/ElvUI_CharNotes.toc", "ElvUI_CharNotes.toc", "feature_check.lua", "syntax_check.lua"):
                (repository / relative_path).write_text("", encoding="utf-8")
            diagnostics = io.StringIO()
            with contextlib.redirect_stderr(diagnostics), contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(check_repository(repository), 1)
            self.assertIn("Core.lua:1: MIRROR", diagnostics.getvalue())


if __name__ == "__main__":
    unittest.main()
