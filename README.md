# SmartStage

SmartStage is a macOS app that drafts Git commit messages from your changes. It uses Apple Intelligence through the Foundation Models framework to generate a subject and an optional description on your Mac. You can edit both before committing.

## Run from source

You’ll need macOS 27 or later, a Mac that supports Apple Intelligence, and Xcode with the macOS 27 SDK. Turn on Apple Intelligence in System Settings and wait for the model to finish downloading.

1. Open `SmartStage.xcodeproj` in Xcode.
2. Select the **SmartStage** scheme and **My Mac** as the run destination.
3. Press **⌘R** to build and run. If Xcode requests a signing team, select yours under **Signing & Capabilities** for the **SmartStage** target.

## Write a commit

Stage the changes you want to commit in Terminal or your Git client. For example, from the root of a repository, you can review and stage individual changes with

```sh
git add -p
git diff --cached
```

1. Click **Choose…** and select the repository folder.
2. Keep **Staged only** selected to draft a message from the changes you just staged.
3. Leave **Include a detailed description** checked for a subject and body, or clear it for a subject alone.
4. Click **Generate Message** and review the draft. For large diffs, SmartStage may shorten the input to fit the model’s context window.
5. Edit the message and click **Commit Staged Changes** to create a local commit.

## Which changes does SmartStage read?

| Option | Git command | Changes used for the draft |
| --- | --- | --- |
| **Staged only** | `git diff --cached` | Changes staged for the next commit, including newly added files. |
| **All tracked** | `git diff HEAD` | Staged and unstaged changes to tracked files since the last commit. This requires an existing commit. |

**Both options commit only what’s staged when you click the commit button.** If you use **All tracked**, check the draft against `git diff --cached` so it describes the changes you’re committing. To include a new file, stage it with `git add <file>` first.
