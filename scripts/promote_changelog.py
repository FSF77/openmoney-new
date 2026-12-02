#!/usr/bin/env python3
"""Promove a seção [Não Publicado] do CHANGELOG.md no momento do release e gera notas em texto puro."""

from __future__ import annotations

import argparse
import re
from pathlib import Path

EMPTY_PLACEHOLDER = "*(Nenhum item pendente)*"
UNRELEASED_TEMPLATE = (
    "## [Não Publicado]\n\n"
    "### Adicionado\n"
    f"- {EMPTY_PLACEHOLDER}\n\n"
    "### Alterado\n"
    f"- {EMPTY_PLACEHOLDER}\n\n"
    "### Corrigido\n"
    f"- {EMPTY_PLACEHOLDER}\n"
)


def _strip_markdown(text: str) -> str:
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
    text = re.sub(r"[`*_]", "", text)
    return re.sub(r"\s+", " ", text).strip()


def _parse_unreleased(block: str) -> tuple[list[tuple[str, list[str]]], list[str]]:
    """Extrai subseções com itens reais e a lista plana de textos para resumo."""
    sections: list[tuple[str, list[str]]] = []
    flat_items: list[str] = []
    current_heading = "Alterado"
    current_items: list[str] = []

    for raw_line in block.splitlines():
        line = raw_line.strip()
        if line.startswith("### "):
            if current_items:
                sections.append((current_heading, current_items))
                current_items = []
            current_heading = line[4:].strip()
        elif line.startswith("- "):
            item_body = line[2:].strip()
            if item_body and item_body != EMPTY_PLACEHOLDER:
                current_items.append(line)
                flat_items.append(_strip_markdown(item_body))

    if current_items:
        sections.append((current_heading, current_items))

    return sections, flat_items


def promote_changelog(
    changelog_path: Path,
    version: str,
    build: str,
    release_date: str,
    cli_notes: str,
) -> str:
    if not changelog_path.exists():
        return cli_notes.strip()

    content = changelog_path.read_text(encoding="utf-8")
    pattern = re.compile(
        r"(## \[Não Publicado\]\s*\n)(.*?)(?=\n---\s*\n|\n## \[|\Z)",
        re.DOTALL,
    )
    match = pattern.search(content)
    if not match:
        return cli_notes.strip()

    unreleased_body = match.group(2)
    sections, flat_items = _parse_unreleased(unreleased_body)
    clean_cli_notes = cli_notes.strip()

    if not sections and not clean_cli_notes:
        return ""

    if sections:
        promoted_lines = [f"## [{version}] — {release_date} (Build {build})"]
        for heading, items in sections:
            promoted_lines.append("")
            promoted_lines.append(f"### {heading}")
            promoted_lines.extend(items)
        promoted_block = "\n".join(promoted_lines) + "\n"
        summary = " | ".join(flat_items[:5])
        if len(flat_items) > 5:
            summary += f" (+{len(flat_items) - 5})"
        resolved_notes = clean_cli_notes if clean_cli_notes else summary
    else:
        promoted_block = (
            f"## [{version}] — {release_date} (Build {build})\n\n"
            f"### Alterado\n- {clean_cli_notes}\n"
        )
        resolved_notes = clean_cli_notes

    rest = content[match.end() :]
    if rest.startswith("\n---"):
        rest = rest[4:]
    rest = rest.lstrip("\n")

    new_content = (
        content[: match.start()]
        + UNRELEASED_TEMPLATE
        + "\n---\n\n"
        + promoted_block
        + "\n---\n\n"
        + rest
    )
    changelog_path.write_text(new_content, encoding="utf-8")
    return resolved_notes


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--changelog", required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--date", required=True)
    parser.add_argument("--notes", default="")
    args = parser.parse_args()

    result = promote_changelog(
        Path(args.changelog),
        args.version,
        args.build,
        args.date,
        args.notes,
    )
    if result:
        print(result)


if __name__ == "__main__":
    main()
