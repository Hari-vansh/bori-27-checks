# Verification runner

Only an owner push to REQUEST on main starts a check. The public fixtures selftest-pass and selftest-fail test container execution. They never certify an application revision.

Live requests contain a random ticket and revision digest. The controller verifies the revision, creates a private report, executes the checks without credentials or networking in the container and records output in the source issue tracker. Public logs contain stage results. Treat a missing report or non-successful job as incomplete verification.

An optional third field `qwen` selects a fixed CPU inference profile. Only this profile downloads the public Qwen3 0.6B Q8_0 weights and llama.cpp b13743. Both SHA-256 values are checked before use. Image preparation runs before private access. The job discards the image with the hosted runner. A request cannot specify a URL, command or model path.

The fixed `qwen-eval` variant sets CHECK_EVALUATION=1 in this same offline image for the longer synthetic evaluation. The short `qwen` profile sets it to 0. Neither profile accepts arbitrary build arguments.
