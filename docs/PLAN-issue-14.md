# Issue #14 — nested Gmail labels hard to discover: sectioned sidebar hides folder expanders

Branch: `fix/14-folder-tree-expanders`

## Cause

`patches/evolution/0039-mail-sidebar-account-avatars.patch` added, inside
`em_folder_tree_set_sectioned`:

```c
gtk_tree_view_set_show_expanders (GTK_TREE_VIEW (folder_tree), !sectioned);
gtk_tree_view_set_level_indentation (GTK_TREE_VIEW (folder_tree),
    sectioned ? FOLDER_TREE_AVATAR_SIZE + 6 : 0);
```

That disables GTK's native disclosure arrows for the whole tree and replaces
nesting with a fixed indentation, so a parent folder with children (e.g.
Gmail `Projects` with `Projects/Current`) shows no expander and the child
looks missing. Only click/double-click toggling remains.

## Plan

1. **Patch fix.** Add `patches/evolution/0064-mail-folder-tree-native-expanders.patch`
   (appended to `patches/evolution/series`) that removes the two override
   lines from `em_folder_tree_set_sectioned` so GTK's native expanders and
   default indentation work again, while keeping the sectioned layout
   (avatar renderer, unread-count column, click-to-toggle on account rows).
   - Keep `folder_tree_sectioned_toggle_row` (click on an account row still
     expands its folders; harmless alongside native arrows).
   - Update the stale doc-comment from 0039 ("without expander arrows") in
     the same patch.
2. **Regenerate/verify.** Re-run patch application (`evolution-mail-ctl
   fetch && patch`; covered by `tests/shell/test_fetch_patch.sh` and
   `test_patches_export.sh`) so 0064 applies cleanly after 0039 and 0053,
   which also touch this function's context.
3. **Tests.**
   - Existing shell tests must pass (`tests/shell/run`).
   - Live check per the issue: expand a Gmail parent label, confirm the
     disclosure arrow appears and expand/collapse works; confirm sectioned
     styling and unread counts are intact.

## Risk

Low-medium. Context offsets in 0053/0039 overlap `em_folder_tree_set_sectioned`;
the new patch must be generated against the current series, not hand-edited
hunks that assume 0039's line numbers.