/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

import { execFileSync } from "node:child_process";
import { appendFileSync } from "node:fs";

const { GITHUB_OUTPUT, GITHUB_REF_NAME, GITHUB_REPOSITORY, GITHUB_SHA } = process.env;
const workflow = "actions/workflows/build-package.yaml";

function githubApiPages(path) {
    return JSON.parse(
        execFileSync(
            "gh",
            ["api", "--paginate", "--slurp", `repos/${GITHUB_REPOSITORY}/${path}`],
            { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] },
        ),
    );
}

function matchesPullRequest(run, pullRequest) {
    const associations = run.pull_requests ?? [];
    if (associations.length > 0) {
        return associations.some(({ number }) => number === pullRequest.number);
    }

    // GitHub can omit the PR association for fork builds.
    const repositoryId = pullRequest.head.repo?.id;
    return repositoryId !== undefined
        && run.display_title === `Build PR #${pullRequest.number}`
        && run.head_repository?.id === repositoryId
        && run.head_branch === pullRequest.head.ref;
}

function selectBuild() {
    const pullRequests = githubApiPages(`commits/${GITHUB_SHA}/pulls`)
        .flat()
        .filter((pr) =>
            pr.merged_at
            && pr.merge_commit_sha === GITHUB_SHA
            && pr.base.ref === GITHUB_REF_NAME,
        );
    if (pullRequests.length !== 1) {
        throw new Error("No unique merged PR matches this push. Select the build using manual promotion.");
    }

    const [pullRequest] = pullRequests;
    const head = pullRequest.head.sha;
    const query = new URLSearchParams({
        event: "pull_request",
        head_sha: head,
        status: "success",
    });

    const runs = githubApiPages(`${workflow}/runs?${query}`)
        .flatMap(({ workflow_runs }) => workflow_runs)
        .filter((run) =>
            run.event === "pull_request"
            && run.conclusion === "success"
            && run.head_sha === head
            && matchesPullRequest(run, pullRequest),
        );
    runs.sort((left, right) => right.id - left.id);

    const run = runs[0];
    if (!run) {
        throw new Error(`No successful build for the merged head of PR #${pullRequest.number}. Select the build using manual promotion.`);
    }

    console.log(`Promoting build ${run.id} from PR #${pullRequest.number}.`);
    appendFileSync(GITHUB_OUTPUT, `run-id=${run.id}\n`);
}

try {
    selectBuild();
} catch (error) {
    console.error(`::error::${error.message}`);
    process.exitCode = 1;
}
