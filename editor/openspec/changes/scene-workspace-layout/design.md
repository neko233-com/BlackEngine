# Workspace layout
Keep four BEL1 records (current plus three user slots). Zero requests retain the existing adaptive layout. Resolve from the original dimensions on client size changes. Clamp in the shared pane geometry used by rendering, hit testing and both native players; never persist clamped preview frames merely because a window resized. Keep Shift+Space transient.

Use a bounded user-local file keyed by normalized project root. Never follow project links, write in projects, or use authored content as a path. Persist only explicit operations and completed drags. When persistence is unavailable keep the active session and tell the user. Use the existing searchable picker for direct, Window and keyboard command access. Do not register project-specific controls.

Use signed captured client pointer samples. Preview relative motion with the initial cursor offset; release commits once. Cancel restores the request, and releases capture only when owned.
