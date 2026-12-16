# Native build and hardware verification

- Run strict lint immediately after changing Swift files. Type checking, SwiftPM tests, and a real Xcode app build are separate checks and cannot replace one another.
- C callbacks must not capture dynamic `Self`. Access callback entry points through concrete static types and verify them with the real app target.
- Validate DDC source, length, command, result, and checksum before accepting a response. NULL responses and bytes left outside a packet must not be interpreted as valid state. Hardware-required transmission timing must be verified on a real link, not bypassed by weakening validation.
- Core behavior tests must be discovered automatically by `make test`. Test packets must come from public specifications or recorded real responses with their source noted. CI must not send hardware writes.
- Input-source selection and per-port signal detection are separate concerns. A successful write proves only that a request was sent; read-back confirms selected input. Video signal, actual picture, and shortcut call chains require separate verification.
- New display-model compatibility requires bidirectional verification while both inputs have valid output, including switching back from an input that is not currently active. Automatic fallback on a blank input does not prove recovery.
- Multiple devices of the same model require stable identity and physical-path disambiguation; scan order must not define target identity. Do not put private device serial numbers into generic profiles.
- Development builds remain in the worktree product directory until accepted. Do not install into system application directories or merge to `main` before acceptance.
