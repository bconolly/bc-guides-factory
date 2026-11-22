These files are minimal STAND-INS for shadcn/ui components, written for this
verification harness because the shadcn registry was unreachable when it was
built. They keep the same export names and the same behaviour that tests rely
on (roles, labels, aria attributes, react-hook-form wiring), but not shadcn's
styling. In your own project, run `npx shadcn@latest add button input label
form table dialog` and delete this folder; the library entries import from
`@/components/ui/*` exactly as a shadcn project does.
