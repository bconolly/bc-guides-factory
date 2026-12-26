# Intent

Item `FEAT-records`. The owner agreed the draft on 23/12/2026 ("Approced").

What I intend to do is stop the main session's own progress records from blocking a review.

## Users

The owner, and anyone building with Armature in a cloud session.

## Problem

The commissar blocks any change to `progress.md` or `deferred.md` in the reviewed changes, so an agent cannot fake its own approval. In a cloud session a separate stop hook asks for everything to be committed whenever the session stops. The main session's own rows then land in the reviewed changes, and the owner has to accept a blocker that is only bookkeeping. This happened on S30-T1 to S30-T4, was accepted in advance for S52-T1 to S52-T5, and is the open finding FEAT-tidy-T1-code-6.

## Must-haves

- The build steps keep the records out of the reviewed changes.
- The commissar's rule stays as it is.
- Nothing in the records is lost.

## Out of scope

- The stop hook, which belongs to the cloud environment and not to this repo.
- Any change to who may accept a finding.

## Platform

The `build-slice` skill, in the template and in this repo's own copy.

## Success

The next task built this way needs no owner acceptance for this reason.
