"""tree-sitter chunking for Rust and TSX.

Rule: a small entry stays one chunk (a whole, copyable unit). A large entry is
split at top-level item boundaries (fn / struct / impl / mod tests / component /
describe block). Attributes and doc comments stay with the item they precede,
and the file's imports are prepended to each chunk when they are short.
"""
from __future__ import annotations

from dataclasses import dataclass

import tree_sitter_rust
import tree_sitter_typescript
from tree_sitter import Language, Node, Parser

from . import config

_LANGS = {
    "rust": Language(tree_sitter_rust.language()),
    "ts": Language(tree_sitter_typescript.language_tsx()),  # TSX grammar also parses .ts
}
_IMPORT_TYPES = {"use_declaration", "import_statement", "extern_crate_declaration"}
_LEADING_TYPES = {"attribute_item", "inner_attribute_item", "line_comment", "block_comment", "comment"}


@dataclass
class Chunk:
    ordinal: int
    symbol: str | None
    code: str
    token_est: int


def token_estimate(text: str) -> int:
    # Rough: code averages ~3.5 characters per token. Good enough for budgeting.
    return max(1, round(len(text) / 3.5))


def _name_of(node: Node, src: bytes) -> str | None:
    def txt(n: Node | None) -> str | None:
        return src[n.start_byte : n.end_byte].decode() if n else None

    if node.type == "export_statement":
        decl = node.child_by_field_name("declaration")
        return _name_of(decl, src) if decl else None
    if node.type == "lexical_declaration":
        for c in node.named_children:
            if c.type == "variable_declarator":
                return txt(c.child_by_field_name("name"))
    if node.type == "impl_item":
        trait, typ = node.child_by_field_name("trait"), node.child_by_field_name("type")
        return f"impl {txt(trait)} for {txt(typ)}" if trait else f"impl {txt(typ)}"
    if node.type == "expression_statement":  # describe("...", () => {...}) in tests
        call = node.named_children[0] if node.named_children else None
        if call is not None and call.type == "call_expression":
            fn = txt(call.child_by_field_name("function"))
            args = call.child_by_field_name("arguments")
            first = args.named_children[0] if args and args.named_children else None
            return f"{fn}: {txt(first).strip(chr(34) + chr(39))}" if first else fn
    return txt(node.child_by_field_name("name"))


def chunk_code(code: str, lang: str, max_tokens: int | None = None) -> list[Chunk]:
    max_tokens = max_tokens or config.MAX_CHUNK_TOKENS
    if token_estimate(code) <= max_tokens:
        return [Chunk(0, None, code.strip("\n"), token_estimate(code))]

    src = code.encode()
    tree = Parser(_LANGS[lang]).parse(src)
    imports: list[str] = []
    items: list[tuple[str | None, str]] = []
    pending: list[Node] = []  # attributes / comments waiting for their item

    for node in tree.root_node.named_children:
        if node.type in _IMPORT_TYPES:
            imports.append(src[node.start_byte : node.end_byte].decode())
            continue
        if node.type in _LEADING_TYPES:
            pending.append(node)
            continue
        start = pending[0].start_byte if pending else node.start_byte
        items.append((_name_of(node, src), src[start : node.end_byte].decode()))
        pending = []
    if pending:  # trailing comments
        items.append((None, src[pending[0].start_byte : pending[-1].end_byte].decode()))

    prelude = "\n".join(imports)
    if token_estimate(prelude) > 150:
        prelude = ""

    # Greedily pack consecutive items up to the budget; a lone oversized item
    # (e.g. a long mod tests) still becomes its own chunk rather than being cut.
    chunks: list[Chunk] = []
    buf: list[tuple[str | None, str]] = []

    def flush() -> None:
        if not buf:
            return
        body = "\n\n".join(t for _, t in buf)
        text = f"{prelude}\n\n{body}" if prelude else body
        symbol = next((s for s, _ in buf if s), None)
        chunks.append(Chunk(len(chunks), symbol, text, token_estimate(text)))
        buf.clear()

    for name, text in items:
        size = sum(token_estimate(t) for _, t in buf) + token_estimate(text)
        is_tests = bool(name) and (name == "tests" or name.startswith("describe"))
        if buf and (size > max_tokens or is_tests):
            flush()
        buf.append((name, text))
    flush()
    return chunks
