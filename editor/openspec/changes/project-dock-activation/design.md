## Context

The existing browser shares the parent window's event map. A permanently visible tree and fixed size column can cover the entire filename area when docked at the right.

## Decisions

- Use one local coordinate space translated by wang-gui. In narrow panes, switch between a full-width folder tree and a full-width virtual file list. Keep breadcrumbs, up and refresh reachable. Use a separate search and view-mode row where height allows.
- The workspace opts in with View.routeExternal. After the usual directory and filename checks, handle pins and length check, explicit activation emits View.external (project-relative, forward slashes). The workspace must consume it immediately, clear it and revalidate at launch. Do not use a shell or run project code from the browser.
- The 64 KiB text limit applies to inline decoding only. Non-routed inspection, image import and standalone preview probes retain their own policies.

## Risks / Trade-offs

Folder and file rows are not simultaneously visible in compact mode. Closing the tree restores the current search and selection. Explicit navigation refreshes the directory as before.
