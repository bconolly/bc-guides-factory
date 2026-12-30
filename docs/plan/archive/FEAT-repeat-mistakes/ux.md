# UX: stop the mistakes that keep repeating (FEAT-repeat-mistakes)

No screens. The owner sees no new step.

## Acceptance criteria

- AC-1: The `magos` agent says that a planned STRIDE row names task and AC ids in "Test or evidence", never a test name, because the test does not exist yet and the file is locked after approval.
- AC-2: `property-tests.md` says how to make a generator reach the cases that matter: build valid input and then change one part, mix it with plain random input, and check that the success branch was reached. It has one short Rust example and stays at 50 lines or fewer.
- AC-3: A new `common-mistakes.md` in the `tdd` skill has three notes: limits on size, count and time; invisible and look-alike characters; and opening a file once, then checking the open handle. Each says when it applies and what to do. The file is 50 lines or fewer and holds no project's name or code.
- AC-4: `SKILL.md` in the `tdd` skill points to `common-mistakes.md` in one line that says when to read it, so a task with no outside input, file or connection does not load it.
- AC-5: Every Rust example compiles and does what its note says, shown once in the task's proof. The root copies match the template, and no existing test is removed or weakened.
