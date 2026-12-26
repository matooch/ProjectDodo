#!/usr/bin/env python3
"""island_plus's and short_days's settings, read from the source text: what the mod offers is what the mod reads.

Every entry the phone shows must be one the mod asks for, so nothing is offered by one file and read by another
under a name it does not have. The files are read as text, never run. Ids are defined and read per mod: what one
mod offers does not count for the other. A setting's shown name is also written down in the mod's README.

usage: island_plus_settings_test.py   from the repository root, with no arguments
"""
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MODS = ("island_plus", "short_days")


def problem(problems, what):
    problems.append(what)


# --- just enough of Lua to read a table literal: strings, numbers, true/false/nil, nested tables -------------------

TOKEN = re.compile(r"""
    (?P<ws>\s+)
  | (?P<comment>--\[(=*)\[.*?\]\=*]|--[^\n]*)
  | (?P<long>\[(=*)\[.*?\]\=*])
  | (?P<short>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')
  | (?P<tick>`(?:\\.|[^`\\])*`)
  | (?P<num>0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<op>\.\.\.|\.\.|[{}()\[\],;=])
""", re.S | re.X)


def tokens(text, problems):
    """The tokens of the source, one at a time: what follows a table need not be readable."""
    at = 0
    while at < len(text):
        m = TOKEN.match(text, at)
        if not m:
            problem(problems, "cannot read the source at %r" % text[at:at + 40])
            return
        at = m.end()
        if m.lastgroup in ("ws", "comment"):
            continue
        yield m.lastgroup, m.group()


class Table(list):
    """A Lua table: what was written in order, and what was given a name."""

    def __init__(self, items=()):
        super().__init__(items)
        self.named = {}


class Reader:
    """Reads one table at a time, and stops there: the rest of the file is none of its business."""

    def __init__(self, toks, problems):
        self.stream = toks
        self.problems = problems
        self.held = []

    def peek(self, ahead=0):
        while len(self.held) <= ahead:
            tok = next(self.stream, (None, None))
            if tok == (None, None):
                self.held.append(tok)
                break
            self.held.append(tok)
        return self.held[ahead]

    def take(self):
        tok = self.peek()
        self.held.pop(0)
        return tok

    def value(self):
        kind, word = self.peek()
        if word == "{":
            return self.table()
        self.take()
        if kind == "short":
            return unquote(word)
        if kind == "long":
            return word.split("\n", 1)[1].rsplit("]" + word[1:-1] + "]", 1)[0] if word.count("]") > 1 else ""
        if kind == "num":
            return float(word, 16) if word[:2].lower() == "0x" else (int(word) if re.fullmatch(r"[-+]?\d+", word) else float(word))
        if kind == "name":
            if word == "true":
                return True
            if word == "false":
                return False
            if word == "nil":
                return None
            problem(self.problems, "a setting is a function, a variable or a call (%s), which this test cannot read" % word)
            return None
        problem(self.problems, "a setting value begins with %r, which this test cannot read" % word)
        return None

    def table(self):
        self.take()  # {
        out = Table()
        while True:
            kind, word = self.peek()
            if word is None:
                problem(self.problems, "a table is never closed")
                return out
            if word == "}":
                self.take()
                return out
            if word in (",", ";"):
                self.take()
                continue
            if word == "[":  # [expr] = value
                self.take()
                key = self.value()
                self.take()  # ]
                if self.peek()[1] == "=":
                    self.take()
                    out.named[key] = self.value()
                else:
                    out.append(key)
                continue
            if kind == "name" and self.peek(1) == ("op", "="):
                self.take()
                self.take()  # =
                out.named[word] = self.value()
                continue
            out.append(self.value())


def unquote(word):
    body = word[1:-1]
    if "\\" not in body:
        return body
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), body)


def literals(text, name, problems):
    """Every table written after `name = {`, in the order they are written."""
    out = []
    for m in re.finditer(r"\b%s\s*=\s*\{" % re.escape(name), text):
        out.append(Reader(tokens(text[m.end() - 1:], problems), problems).table())
    return out


def literal(text, name, problems):
    """The first table after `name = {` that has something in it, or None when there is none."""
    for table in literals(text, name, problems):
        if table:
            return table
    return None


def offered(entry, where, defined, problems):
    """One entry of a settings table: check what it says about itself, and say what it is called."""
    ident = entry[0]
    if ident in defined:
        problem(problems, "%s is offered by both %s and %s" % (ident, defined[ident], where))
    defined[ident] = where
    low = entry[1] if len(entry) > 1 else None
    shown = entry.named.get("name")
    if not isinstance(shown, str) or not shown.strip():
        problem(problems, "%s is shown as nothing: it has no name" % ident)
        return None
    if isinstance(low, bool) or not isinstance(low, (int, float)):
        return shown
    for bound, words in (("min", "at least %s"), ("max", "at most %s")):
        limit = entry.named.get(bound)
        if not isinstance(limit, (int, float)) or isinstance(limit, bool):
            continue
        if (bound == "min" and low < limit) or (bound == "max" and low > limit):
            problem(problems, "%s defaults to %s, which is not %s" % (ident, low, words % limit))
    return shown


# --- what the mod offers ------------------------------------------------------------------------------------------

def settings_files(folder, main, problems):
    """Every (file as a problem names it, its text) the mod writes settings in.

    A mod with a features/ folder and a FEATURES list offers them there; one without, as short_days does, requires
    its parts beside main.luau, and each of those has a title and settings as a feature has.
    """
    out = []
    names = literal(main, "FEATURES", problems)
    if names is None:
        names = re.findall(r"\brequire\(\s*\"./([A-Za-z_][A-Za-z0-9_]*)\"\s*\)", main)
        if not names:
            problem(problems, "main.luau has no FEATURES list and requires no part, so nothing to check")
    for name in names or []:
        file = "features/%s.luau" % name if os.path.isdir(os.path.join(folder, "features")) else "%s.luau" % name
        path = os.path.join(folder, file)
        if not os.path.exists(path):
            problem(problems, "%s is offered as %s, which is not there" % (name, file))
            continue
        out.append((file, open(path, encoding="utf-8").read()))
    return out


def settings_of(file, text, problems):
    """The settings table one feature or one part writes: the entries it lists, or the ones its groups build."""
    if not re.search(r"\btitle\s*=\s*\"", text):
        problem(problems, "%s has no title, so its settings have no heading" % file)
    written = literals(text, "settings", problems)
    settings = next((table for table in written if table), None)
    if settings is None:
        settings, groups = Table(), literal(text, "GROUPS", problems)
        # unlocks builds its entries from its groups: a group's first two strings are what the phone shows
        for group in groups or []:
            entry = Table(group[:2] if group and isinstance(group[0], str) else [])
            entry.named["name"] = group[1] if len(group) > 1 else None
            settings.append(entry)
        if not written and not groups:
            problem(problems, "%s offers nothing and says so nowhere" % file)
    return settings


# --- what a mod writes down besides its code ----------------------------------------------------------------------

def written_names(folder, problems):
    """The first column of every table in the mod's README: where a setting's shown name is written down."""
    path = os.path.join(folder, "README.md")
    if not os.path.exists(path):
        problem(problems, "there is no README.md to write the settings down in")
        return set()
    out = set()
    for line in open(path, encoding="utf-8").read().split("\n"):
        line = line.strip()
        if not line.startswith("|"):
            continue
        first = line[1:].split("|")[0].strip()
        if first and not re.fullmatch(r"[-:\s]+", first):
            out.add(first)
    return out


def named(folder, problems):
    """metadata.json, which the launcher reads the mod's name from."""
    path = os.path.join(folder, "metadata.json")
    try:
        meta = json.load(open(path, encoding="utf-8"))
    except (OSError, ValueError) as why:
        problem(problems, "metadata.json cannot be read as JSON: %s" % why)
        return
    if not isinstance(meta.get("Name"), str) or not meta["Name"].strip():
        problem(problems, "metadata.json has no Name, so the launcher has nothing to call the mod")


# --- one mod, on its own -----------------------------------------------------------------------------------------

def check(mod):
    folder = os.path.join(ROOT, "mods", mod)
    problems = []
    defined = {}  # id -> the file that offers it

    main = open(os.path.join(folder, "main.luau"), encoding="utf-8").read()

    # what main.luau offers itself, before any feature: the entry written beside its own title
    for m in re.finditer(r"\bentries\s*=\s*\{\s*\},\s*\{", main):
        for item in Reader(tokens(main[m.end() - 1:], problems), problems).table():
            if isinstance(item, Table) and item and isinstance(item[0], str):
                offered(item, "main.luau", defined, problems)

    shown = []
    for file, text in settings_files(folder, main, problems):
        for entry in settings_of(file, text, problems):
            if not entry or not isinstance(entry[0], str):
                problem(problems, "%s has an entry with no name to read it by" % file)
                continue
            name = offered(entry, file, defined, problems)
            if name:
                shown.append((entry[0], name))

    # --- what the mod reads ------------------------------------------------------------------------------------

    reads = set()
    for here, _, all_files in os.walk(folder):
        for one in all_files:
            if not one.endswith(".luau"):
                continue
            text = open(os.path.join(here, one), encoding="utf-8").read()
            for ident in re.findall(r"\bsettings\.([A-Za-z_][A-Za-z0-9_]*)", text):
                reads.add(ident)

    for ident in sorted(reads):
        if ident not in defined:
            problem(problems, "%s is read as settings.%s but no feature offers it" % (mod, ident))

    # --- what the mod writes down ------------------------------------------------------------------------------

    in_readme = written_names(folder, problems)
    for ident, name in shown:
        if not any(row == name or row.startswith(name + " (") for row in in_readme):  # "Steps to undo (terrain)"
            problem(problems, "%s is shown as %r, which the README does not write down in a table" % (ident, name))
    named(folder, problems)

    for what in problems:
        print(what)
    if not problems:
        print("%s settings: ok" % mod)
    return problems


if __name__ == "__main__":
    bad = []
    for mod in MODS:
        bad += check(mod)
    sys.exit(1 if bad else 0)