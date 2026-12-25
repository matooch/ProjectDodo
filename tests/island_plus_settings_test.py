#!/usr/bin/env python3
"""island_plus's settings, read from the source text: what the mod offers is what the mod reads.

Every entry the phone shows must be one the mod asks for, so nothing is offered by one file and read by another
under a name it does not have. The files are read as text, never run.

usage: island_plus_settings_test.py   from the repository root, with no arguments
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MOD = os.path.join(ROOT, "mods", "island_plus")
FEATURES = os.path.join(MOD, "features")
problems = []


def problem(what):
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


def tokens(text):
    """The tokens of the source, one at a time: what follows a table need not be readable."""
    at = 0
    while at < len(text):
        m = TOKEN.match(text, at)
        if not m:
            problem("cannot read the source at %r" % text[at:at + 40])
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

    def __init__(self, toks):
        self.stream = toks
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
            problem("a setting is a function, a variable or a call (%s), which this test cannot read" % word)
            return None
        problem("a setting value begins with %r, which this test cannot read" % word)
        return None

    def table(self):
        self.take()  # {
        out = Table()
        while True:
            kind, word = self.peek()
            if word is None:
                problem("a table is never closed")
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


def literals(text, name):
    """Every table written after `name = {`, in the order they are written."""
    out = []
    for m in re.finditer(r"\b%s\s*=\s*\{" % re.escape(name), text):
        out.append(Reader(tokens(text[m.end() - 1:])).table())
    return out


def literal(text, name):
    """The first table after `name = {` that has something in it, or None when there is none."""
    for table in literals(text, name):
        if table:
            return table
    return None


def offered(entry, where):
    """One entry of a settings table: check what it says about itself, and say what it is called."""
    ident = entry[0]
    if ident in defined:
        problem("%s is offered by both %s and %s" % (ident, defined[ident], where))
    defined[ident] = where
    low = entry[1] if len(entry) > 1 else None
    shown = entry.named.get("name")
    if not isinstance(shown, str) or not shown.strip():
        problem("%s is shown as nothing: it has no name" % ident)
    if isinstance(low, bool) or not isinstance(low, (int, float)):
        return
    for bound, words in (("min", "at least %s"), ("max", "at most %s")):
        limit = entry.named.get(bound)
        if not isinstance(limit, (int, float)) or isinstance(limit, bool):
            continue
        if (bound == "min" and low < limit) or (bound == "max" and low > limit):
            problem("%s defaults to %s, which is not %s" % (ident, low, words % limit))


# --- what the mod offers ------------------------------------------------------------------------------------------

main = open(os.path.join(MOD, "main.luau"), encoding="utf-8").read()
names = literal(main, "FEATURES")
if names is None:
    problem("main.luau has no FEATURES list, so nothing to check")
    names = []

defined = {}  # id -> the file that offers it

# what main.luau offers itself, before any feature: the entry written beside its own title
for m in re.finditer(r"\bentries\s*=\s*\{\s*\},\s*\{", main):
    for item in Reader(tokens(main[m.end() - 1:])).table():
        if isinstance(item, Table) and item and isinstance(item[0], str):
            offered(item, "main.luau")

for name in names:
    path = os.path.join(FEATURES, "%s.luau" % name)
    if not os.path.exists(path):
        problem("%s is in FEATURES but features/%s.luau is not there" % (name, name))
        continue
    file = "features/%s.luau" % name
    text = open(path, encoding="utf-8").read()
    if not re.search(r"\btitle\s*=\s*\"", text):
        problem("%s has no title, so its settings have no heading" % file)
    written = literals(text, "settings")
    settings = next((table for table in written if table), None)
    if settings is None:
        settings, groups = Table(), literal(text, "GROUPS")
        # unlocks builds its entries from its groups: a group's first two strings are what the phone shows
        for group in groups or []:
            entry = Table(group[:2] if group and isinstance(group[0], str) else [])
            entry.named["name"] = group[1] if len(group) > 1 else None
            settings.append(entry)
        if not written and not groups:
            problem("%s offers nothing and says so nowhere" % file)
    for entry in settings:
        if not entry or not isinstance(entry[0], str):
            problem("%s has an entry with no name to read it by" % file)
            continue
        offered(entry, file)

# --- what the mod reads ------------------------------------------------------------------------------------------

reads = set()
for folder, _, all_files in os.walk(MOD):
    for one in all_files:
        if not one.endswith(".luau"):
            continue
        text = open(os.path.join(folder, one), encoding="utf-8").read()
        for ident in re.findall(r"\bsettings\.([A-Za-z_][A-Za-z0-9_]*)", text):
            reads.add(ident)

for ident in sorted(reads):
    if ident not in defined:
        problem("%s is read as settings.%s but no feature offers it" % (ident, ident))

for what in problems:
    print(what)
if not problems:
    print("island_plus settings: ok")
sys.exit(1 if problems else 0)