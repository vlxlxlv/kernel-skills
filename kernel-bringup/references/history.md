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

## Split a finished work tree into commits

When all changes lie in one work tree, do not do it by hand:

1. `git diff -U0` gives the smallest hunks. Give each hunk a commit by rules on file
   and content, and let the script stop on a hunk without a rule.
2. Build each file from the old text plus the hunks of all commits so far. That is
   exact, no patch has to apply.
3. Write the result with `hash-object`, `update-index` on a separate index and
   `commit-tree`. HEAD, index and work tree stay untouched.
4. The tree of the last commit has to be the tree of the work tree.

Sources of others come first as an unmodified import with repository and commit in
the message, then your changes. So everybody can see what is yours.

## Device tree for LineageOS

Read the rules before you clean up: the submission expectations in the wiki, the
device support requirements and the AI policy in the charter. Often missed:

- the vendor tree comes only from `extract-files.py`. Never edit it by hand
- blobs from another ROM: own section with its fingerprint, SHA1 pinned
- dependencies only from the LineageOS organization
- no apps or services that work around a missing piece
- look for an official tree of the **same SoC** first
- the AI policy asks for an `Assisted-by` line. The submitter has to understand and
  explain each line, and writes the answers to the reviewers

## Pushing

- Before a forced push: is the remote tip still yours? Use
  `--force-with-lease=<branch>:<old hash>` and keep the old tip in a local ref.
- Ask before the first push: which repository, which branch name, which base.
- The base has to be visible as the Android common kernel. Pushing the history
  of Linus step by step looks like a different tree to a reader.
- GitHub refuses more than 2 GB in one push, and the full history is larger.
  Fork or import the common kernel first, or push in several steps.
