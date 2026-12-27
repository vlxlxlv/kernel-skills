# Commit history of a port

For trees that should pass a LineageOS review.

## Order

1. The Android common branch, untouched, with its own history.
2. The SoC port. Keep author, author date and message of every commit.
3. Changes that adapt the port to this kernel version.
4. The board: `Import <codename> devicetrees` first, then one
   `Import <vendor> changes` commit per subsystem (display, touch, flashlight,
   camera, filesystem, sound).
5. Features and fixes, grouped by subsystem.
6. The defconfig last, with a reason for each option that is not obvious.

## Rules

- One topic per commit. No mega commits.
- A fix goes into the commit that added the bug if that commit is yours. A fix
  for the work of someone else stays separate.
- No "fix typo", "sort" or "drop unused" commits at the end.
- Subject: `subsystem: Do something`, technical names in backticks. The body
  says what went wrong and why this is right, with the log line if there is one.
- One `Signed-off-by` per person. Ask the maintainer about other trailers, such
  as co-authors or "cherry picked from", before adding any.
- Do not state a guess as a fact in a message. It stays in the history.

## Rewriting without risk

Rebuild the series on a new branch and keep the old one. `git merge-tree
--write-tree --merge-base=C^ NEW C` picks a commit without a working tree, so a
script can reorder and fold hundreds of commits in seconds and stop at the
first conflict. Afterwards the two trees have to be identical:

    test "$(git rev-parse new^{tree})" = "$(git rev-parse old^{tree})"

The commits in the middle were not built one by one. Say so.

## Pushing

- Ask before the first push: which repository, which branch name, which base.
- The base has to be visible as the Android common kernel. Pushing the history
  of Linus step by step looks like a different tree to a reader.
- GitHub refuses more than 2 GB in one push, and the full history is larger.
  Fork or import the common kernel first, or push in several steps.
