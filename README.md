# Verification runner

Only an owner push to REQUEST on main starts a check. The public fixtures selftest-pass and selftest-fail test container execution. They never certify an application revision.

Live requests contain a random ticket and revision digest. The controller verifies the revision, creates a private report, executes the checks without credentials or networking in the container and records output in the source issue tracker. Public logs contain stage results. Treat a missing report or non-successful job as incomplete verification.
