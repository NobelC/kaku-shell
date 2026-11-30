# RULES.md — neo-brutalism-desktop

This document defines the architectural boundaries, visual identity, coding standards, and contribution expectations for `neo-brutalism-desktop`.

---

## 1. Philosophy & Aesthetics

The desktop follows a Japanese industrial neo-brutalist visual system across **Niri**, **Quickshell**, **Matugen**, and integrated applications.

* **Hard Geometry:** Sharp 90° corners (`radius: 0` / `0px` / plain borders), defined borders, and hard offset shadows with zero blur (`softness 0`).
* **Cross-Stack Consistency:** Palettes and visual tokens should stay coherent across Niri, Quickshell, Matugen templates, terminal/editor/TUI tools, GTK/Qt, and session/boot components.
* **Allowed Brutalist Accents:** Halftone dot patterns, mechanical or glitch-style transitions, hard animations (such as crisp slides), double-framed boxes, segmented gauges, and technical `//` HUD markers are encouraged when they serve structure and readability.
* **No Decorative Fluff:** Avoid soft drop shadows, rounded pill clutter, or visual noise that breaks structural clarity.

---

## 2. Language & Comments

* **English Only in Code:** All comments, internal messages, error strings, and code-level notes must be written in **English**.
* **Simple, Direct Comments:** Keep comments straightforward and plain—no decorative ASCII boxes, banner borders, or noisy dividers.
* **When to Comment:** Use comments for non-obvious logic, structural separation between sections, and concise guides explaining what larger blocks or functions do.

### Documenting Contributions & Changes

For substantial changes, contributors should explain architectural decisions clearly and provide evidence appropriate to the type of change:

* **Before vs. After Comparison:** Explicitly compare the new behavior or structure against the previous implementation.
* **Performance Claims:** If a contribution claims a performance improvement, include baseline metrics versus post-change metrics so the impact is measurable and verifiable.
* **Aesthetic / UI Changes:** If a change affects visual appearance or layout, include screenshots showing the result matches the neo-brutalist aesthetic so reviewers and users can see it in the repository.

---

## 3. Code Conventions & Style

* **Bash Scripts:** Use `set -euo pipefail`, validate inputs and required commands/paths, avoid silent fallbacks to hardcoded machine paths or usernames, and keep quoting and exit codes explicit.
* **Consistency:** Match existing naming conventions, formatting, and indentation in the target file or module.
* **Validation Before Submitting:** Run relevant checks before finishing changes—such as `niri validate`, `qs log` (or Quickshell runtime/syntax checks), `bash -n` / `shellcheck`, and `bash scripts/_tests/smoke.sh`.

---

## 4. Repository Structure & Boundaries

Keep tracked files organized by role and strictly separate portable configuration from local machine state:

* **`config/`**: Dotfiles and user configurations managed via **GNU Stow** (`auto-stow`), mirroring target paths under `$HOME`.
* **`scripts/`**: Executable automation, setup, and helper utilities linked into `~/.local/bin/`, plus tests under `scripts/_tests/`.
* **`system/`**: System-level assets and integration files (such as `pacman` hooks, greeter/login config, boot/splash themes, and system helpers).
* **`packages/`**: Explicit package lists and manifests (`pacman.txt`, `paru.txt`, `appimages.tsv`).

### Strictly Out of Bounds (Do Not Commit)

* Personal data (names, emails, personal notes, private tokens, or credentials).
* Machine-specific hardcoded paths, monitor layouts, or single-user assumptions.
* Temporary files, editor swap/backup files, build artifacts, caches, and runtime-generated outputs (such as generated theme outputs).
* Use local untracked overrides (such as `~/.gitconfig.local` or `~/.zshrc.local`) for personal or host-specific settings.

---

## 5. Pruning & Maintenance

* **Zero Dead Code:** Remove unused functions, unreferenced files, orphaned variables, obsolete comments, and leftover references from removed features.
* **No Purpose-Free Duplication:** Avoid copy-pasted blocks or duplicate configs that serve no distinct purpose.

---

## 6. AI Usage Policy

AI-assisted contributions are welcome under the following conditions:

* **Manual Review & Comprehension:** Review every AI-generated line by hand, ensure it strictly follows what was requested, and understand how it differs from the existing code.
* **No Massive Dumps:** Avoid large, sweeping changes that are hard to audit line by line.
* **Atomic, Targeted Fixes:** Keep contributions focused and atomic—solving real issues or making clear, scoped improvements rather than submitting broad, unvetted output from generic prompts like *"improve the performance of this entire project."*
