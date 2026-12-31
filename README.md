# SmartStage

SmartStage is a macOS app for staging changes, drafting Git commit messages, and pushing branches. It uses Apple Intelligence through the Foundation Models framework to generate a subject and an optional description on your Mac. You can edit both before committing.

## Run from source

You’ll need macOS 27 or later, a Mac that supports Apple Intelligence, and Xcode with the macOS 27 SDK. Turn on Apple Intelligence in System Settings and wait for the model to finish downloading. SmartStage uses `/usr/bin/git` and your existing Git configuration.

1. Open `SmartStage.xcodeproj` in Xcode.
2. Select the **SmartStage** scheme and **My Mac** as the run destination.
3. Press **⌘R** to build and run. If Xcode requests a signing team, select yours under **Signing & Capabilities** for the **SmartStage** target.

## Write a commit

1. Click **Choose…** and select the repository folder.
2. Click **Stage All** to run `git add -A` across the repository. This stages new files, edits, and deletions. To commit a subset, stage it in your Git client or use `git add -p` in Terminal and skip **Stage All**.
3. Keep **Staged only** selected to draft a message from the changes you plan to commit. Clear **Include a detailed description** if you only want a subject.
4. Click **Generate Message**. SmartStage aims for a single-line subject of 50 characters or fewer and summarizes the changes in prose when you include a description.
5. Review and edit the draft, then click **Commit Staged Changes** to create a local commit. SmartStage uses the changed lines from the diff. When the diff exceeds the model’s context window, it summarizes sections separately and combines those summaries into a single draft. Use `git diff --cached` to review the full staged changes.

## Which changes does SmartStage read?

| Option | Git command | Changes used for the draft |
| --- | --- | --- |
| **Staged only** | `git diff --cached` | Changes staged for the next commit, including newly added files. |
| **All tracked** | `git diff HEAD` | Staged and unstaged changes to tracked files since the last commit. This requires an existing commit. |

**Both options commit only what’s staged when you click the commit button.** If you use **All tracked**, check the draft against `git diff --cached` so it describes the changes you’re committing.

## Push a branch

After committing, click **Push** to send the saved local branch to the saved remote. The defaults are `main` and `origin`. Hover over **Push** to check the destination.

To change it, click the **down chevron** beside **Push**, enter the remote and branch, and click **Push** in the sheet. SmartStage remembers the destination after a successful push and uses it across repositories.

The branch field determines which branch Git pushes. If you committed on a feature branch, enter that branch’s name. You can check the current branch with `git branch --show-current` and list configured remotes with `git remote -v`.

Click **New Message** to start another commit. Pushing is optional.
