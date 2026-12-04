#!/usr/bin/env python3
"""Enforce repository naming, documentation and source-mirror conventions."""

import argparse
import ast
import re
import sys
from dataclasses import dataclass
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
# Ignore string contents and comments, including Lua's arbitrary long-bracket levels.
LUA_TOKEN = re.compile(
    r"(?P<whitespace>\s+)|(?P<comment>--\[(?P<comment_level>=*)\[.*?\](?P=comment_level)\]|--[^\r\n]*)"
    r"|(?P<long_string>\[(?P<string_level>=*)\[.*?\](?P=string_level)\])"
    r"|(?P<string>\"(?:\\[\s\S]|[^\"\\])*\"|'(?:\\[\s\S]|[^'\\])*')"
    r"|(?P<identifier>[A-Za-z_][A-Za-z0-9_]*)|(?P<symbol>\.\.\.|\S)",
    re.DOTALL,
)
# These vague abbreviations are explicitly disallowed by the local coding standard.
VAGUE_NAMES = frozenset({"cfg", "tmp", "res", "fn", "msg", "err", "idx", "rec", "args", "opts", "win", "btn", "lbl", "tex", "obj", "val", "prev", "cur", "dest", "src", "cb", "uid", "str", "num", "tbl", "ret", "param", "arg"})
COUNTERS = frozenset({"i", "j", "k"})


@dataclass(frozen=True)
class Token:
    """One Lua lexical token; quoted strings and comments cannot become keywords."""

    value: str
    kind: str
    line: int
    offset: int


@dataclass(frozen=True)
class Issue:
    """A source location and actionable quality-rule violation."""

    line: int
    rule: str
    message: str


@dataclass
class FunctionBlock:
    """Track return documentation for the currently parsed Lua function."""

    line: int
    has_return_doc: bool
    returns_value: bool = False


def tokenize_lua(source: str) -> list[Token]:
    """Tokenize Lua without interpreting comments or strings as program code.

    Args:
        source: UTF-8 Lua source decoded to text.
    Returns:
        Ordered significant tokens with one-based source line numbers.
    """
    tokens = []
    line = 1
    for match in LUA_TOKEN.finditer(source):
        kind = match.lastgroup
        if kind not in {"whitespace", "comment"}:
            tokens.append(Token(match.group(), kind, line, match.start()))
        line += match.group().count("\n")
    return tokens


def name_issue(token: Token, numeric_counter: bool = False) -> Issue | None:
    """Reject single-letter and explicitly vague identifiers in declarations.

    Args:
        token: Declared variable, function or parameter name.
        numeric_counter: True only for a simple numeric for-loop counter.
    Returns:
        Naming violation, or None when the name passes the mechanical rules.
    """
    if numeric_counter and token.value in COUNTERS:
        return None
    if len(token.value) == 1 or token.value in VAGUE_NAMES:
        return Issue(token.line, "NAME", f"Use a descriptive identifier instead of {token.value!r}.")
    return None


def documentation_before(lines: list[str], line: int) -> list[str]:
    """Read the contiguous LuaDoc block immediately above a function.

    Args:
        lines: Source split into lines without newline characters.
        line: One-based line number of the declaration or callback.
    Returns:
        Documentation lines in source order; empty if no adjacent block exists.
    """
    documentation = []
    for previous_line in reversed(lines[:line - 1]):
        if not previous_line.lstrip().startswith("---"):
            break
        documentation.append(previous_line.strip()[3:].strip())
    return list(reversed(documentation))


def inspect_lua(source: str) -> list[Issue]:
    """Check Lua declarations, callbacks and documentation without executing code.

    Args:
        source: Syntactically valid Lua source (CI also runs the Lua compiler).
    Returns:
        Naming and documentation violations, with source line numbers. Functions
        returning values must declare a return contract; every explicit parameter
        must have exactly one typed and described annotation. This is a structural
        check, not a proof of semantic correctness or completeness.
    """
    tokens = tokenize_lua(source)
    lines = source.splitlines()
    issues = []
    blocks = []
    functions = []

    def check_name(token: Token, numeric_counter: bool = False) -> None:
        """Append a naming violation to this file's diagnostics.

        Args:
            token: Identifier declaration to inspect.
            numeric_counter: Whether the identifier is a numeric loop counter.
        """
        issue = name_issue(token, numeric_counter)
        if issue:
            issues.append(issue)

    def value_at(index: int) -> str:
        """Read a significant token without raising at the end of the source.

        Args:
            index: Zero-based position in the token stream.
        Returns:
            Token text, or an empty string beyond the final token.
        """
        return tokens[index].value if index < len(tokens) else ""

    for token_index, token in enumerate(tokens):
        if token.kind != "identifier":
            continue
        if token.value in {"local", "for"} and value_at(token_index + 1) != "function":
            declaration_index = token_index + 1
            while declaration_index < len(tokens) and tokens[declaration_index].kind == "identifier":
                declaration = tokens[declaration_index]
                numeric_counter = token.value == "for" and value_at(declaration_index + 1) == "="
                check_name(declaration, numeric_counter)
                if value_at(declaration_index + 1) != ",":
                    break
                declaration_index += 2
        elif token.value == "function":
            declaration_index = token_index + 1
            if value_at(declaration_index) != "(":
                # Dotted fields and method names may be stable public API contracts.
                if value_at(declaration_index + 1) == "(":
                    check_name(tokens[declaration_index])
                while declaration_index < len(tokens) and value_at(declaration_index) != "(":
                    declaration_index += 1
            parameter_index = declaration_index + 1
            parameters = []
            while parameter_index < len(tokens) and value_at(parameter_index) != ")":
                parameter = tokens[parameter_index]
                if parameter.value != ",":
                    parameters.append(parameter.value)
                    if parameter.value != "...":
                        check_name(parameter)
                parameter_index += 1
            documentation = documentation_before(lines, token.line)
            if not any(text and not text.startswith("@") for text in documentation):
                issues.append(Issue(token.line, "DOC", "Add an adjacent LuaDoc purpose description."))
            documented_parameters = []
            has_return_doc = False
            for annotation in documentation:
                if annotation.startswith("@param "):
                    parts = annotation.split(maxsplit=3)
                    if len(parts) != 4:
                        issues.append(Issue(token.line, "PARAM", f"Parameter annotation needs a name, type and description: {annotation}"))
                    if len(parts) >= 2:
                        documented_parameters.append(parts[1].removesuffix("?"))
                elif annotation.startswith("@return "):
                    if len(annotation.split(maxsplit=3)) != 4:
                        issues.append(Issue(token.line, "RETURN", "Return annotation needs a type, name and description."))
                    else:
                        has_return_doc = True
            for parameter_name in parameters:
                if documented_parameters.count(parameter_name) != 1:
                    issues.append(Issue(token.line, "PARAM", f"Document parameter {parameter_name!r} exactly once with @param."))
            for parameter_name in set(documented_parameters) - set(parameters):
                issues.append(Issue(token.line, "PARAM", f"Remove stale @param {parameter_name!r}."))
            function_block = FunctionBlock(token.line, has_return_doc)
            blocks.append(function_block)
            functions.append(function_block)
        elif token.value in {"if", "do", "repeat"}:
            blocks.append(token.value)
        elif token.value in {"end", "until"} and blocks:
            closing_block = blocks.pop()
            if isinstance(closing_block, FunctionBlock):
                functions.pop()
                if closing_block.returns_value and not closing_block.has_return_doc:
                    issues.append(Issue(closing_block.line, "RETURN", "Document returned values with @return."))
        elif token.value == "return" and functions:
            if value_at(token_index + 1) not in {"", "end", "else", "elseif", "until", ";"}:
                functions[-1].returns_value = True
    return sorted(issues, key=lambda issue: (issue.line, issue.rule, issue.message))


def inspect_python(source: str) -> list[Issue]:
    """Check Python function docstrings and declared variable names via its AST.

    Args:
        source: Python source decoded to text.
    Returns:
        Syntax, missing-docstring and single-character binding diagnostics.
        The detailed meaning of docstrings remains a code-review responsibility.
    """
    try:
        tree = ast.parse(source)
    except SyntaxError as error:
        return [Issue(error.lineno or 1, "SYNTAX", str(error))]
    issues = []
    # Python's for loops are iterator loops; no numeric-for exception applies.
    for node in ast.walk(tree):
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            if not ast.get_docstring(node):
                issues.append(Issue(node.lineno, "DOC", f"Add a docstring to {node.name}."))
            if len(node.name) == 1:
                issues.append(Issue(node.lineno, "NAME", f"Use a descriptive function name instead of {node.name!r}."))
        identifier = None
        if isinstance(node, ast.Name) and isinstance(node.ctx, ast.Store):
            identifier = node.id
        elif isinstance(node, ast.arg):
            identifier = node.arg
        if identifier is not None and len(identifier) == 1:
            issues.append(Issue(node.lineno, "NAME", f"Use a descriptive identifier instead of {identifier!r}."))
    return sorted(issues, key=lambda issue: (issue.line, issue.rule, issue.message))


def check_repository(root: Path) -> int:
    """Check production Lua, Lua tests, Python tooling and the root source mirror.

    Args:
        root: Repository root containing CharNotes, tests and scripts.
    Returns:
        Number of structural violations; prints actionable diagnostics to stderr.
    """
    runtime_files = sorted((root / "CharNotes").rglob("*.lua"))
    lua_files = runtime_files + sorted((root / "tests").rglob("*.lua")) + [root / "syntax_check.lua", root / "feature_check.lua"]
    python_files = sorted((root / "scripts").rglob("*.py")) + sorted((root / "tests").rglob("*.py"))
    violations = 0
    for path in lua_files + python_files:
        if not path.is_file():
            print(f"{path.relative_to(root)}:1: MISSING: Expected source file is missing.", file=sys.stderr)
            violations += 1
            continue
        source = path.read_text(encoding="utf-8-sig")
        inspector = inspect_lua if path.suffix == ".lua" else inspect_python
        for issue in inspector(source):
            print(f"{path.relative_to(root)}:{issue.line}: {issue.rule}: {issue.message}", file=sys.stderr)
            violations += 1
    if not runtime_files:
        print("CharNotes:1: MISSING: No runtime Lua files found.", file=sys.stderr)
        violations += 1
    # The legacy root source mirror is intentional. Check exact content without
    # allowing differing Windows/Unix line endings to cause false failures.
    for runtime_path in runtime_files + [root / "CharNotes" / "ElvUI_CharNotes.toc"]:
        mirror_path = root / runtime_path.relative_to(root / "CharNotes")
        if not mirror_path.is_file() or mirror_path.read_text(encoding="utf-8-sig") != runtime_path.read_text(encoding="utf-8-sig"):
            print(f"{mirror_path.relative_to(root)}:1: MIRROR: Must match {runtime_path.relative_to(root)}.", file=sys.stderr)
            violations += 1
    print(f"Code quality: {len(lua_files)} Lua files, {len(python_files)} Python files, {violations} violations.")
    return violations


def main() -> int:
    """Run the quality gate without modifying source files or requiring dependencies.

    Returns:
        Zero for a clean repository; one if any quality check fails.
    """
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="Repository root (default: this repository)")
    arguments = parser.parse_args()
    return 1 if check_repository(arguments.root.resolve()) else 0


if __name__ == "__main__":
    raise SystemExit(main())
