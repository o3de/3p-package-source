/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

import { execFileSync } from "node:child_process";
import { appendFileSync } from "node:fs";

const {
    GITHUB_EVENT_NAME,
    GITHUB_OUTPUT,
    GITHUB_REF_NAME,
    GITHUB_REPOSITORY,
    GITHUB_SHA,
    PR_NUMBER = "",
    RUN_ID = "",
} = process.env;

const workflow = "actions/workflows/build-package.yaml";

function githubApi(path, ...flags) {
    const args = ["api", ...flags, `repos/${GITHUB_REPOSITORY}/${path}`];
    const response = execFileSync("gh", args, {
        encoding: "utf8",
        maxBuffer: 16 * 1024 * 1024,
        stdio: ["ignore", "pipe", "inherit"],
    });

    return JSON.parse(response);
}

function githubApiPages(path) {
    return githubApi(path, "--paginate", "--slurp");
}

function mergedPullRequest() {
    const matches = githubApiPages(`commits/${GITHUB_SHA}/pulls`)
        .flat()
        .filter(
            (pr) =>
                pr.merged_at &&
                pr.merge_commit_sha === GITHUB_SHA &&
                pr.base.ref === GITHUB_REF_NAME,
        );

    if (matches.length > 1) {
        throw new Error("Multiple PRs match the merge commit.");
    }

    return matches[0];
}

function isSuccessfulPullRequestRun(run) {
    return run.event === "pull_request" && run.conclusion === "success";
}

function matchesPullRequest(run, number) {
    const associations = run.pull_requests ?? [];
    if (associations.length > 0) {
        return associations.some((pr) => pr.number === number);
    }

    // GitHub can omit the PR association for fork builds.
    return run.display_title === `Build PR #${number}`;
}

function successfulRunFor(pullRequest) {
    const head = pullRequest.head.sha;
    const query = new URLSearchParams({
        event: "pull_request",
        head_sha: head,
        status: "success",
    });

    const runs = githubApiPages(`${workflow}/runs?${query}`)
        .flatMap((page) => page.workflow_runs)
        .filter(
            (run) =>
                isSuccessfulPullRequestRun(run) &&
                run.head_sha === head &&
                matchesPullRequest(run, pullRequest.number),
        );

    runs.sort((left, right) => right.id - left.id);
    return runs[0]?.id;
}

function verifyRun(id) {
    const { id: workflowId } = githubApi(workflow);
    const run = githubApi(`actions/runs/${id}`);

    if (run.workflow_id !== workflowId || !isSuccessfulPullRequestRun(run)) {
        throw new Error(`Run ${id} must be a successful Build Packages PR run.`);
    }

    return id;
}

function selectBuild() {
    const isPush = GITHUB_EVENT_NAME === "push";
    const isNumber = /^[0-9]+$/;
    let pullRequest;
    let runId;

    if (isPush) {
        pullRequest = mergedPullRequest();
        if (!pullRequest) {
            console.log("No merged PR matches this push.");
            return;
        }
    } else if (isNumber.test(RUN_ID) && !PR_NUMBER) {
        runId = verifyRun(RUN_ID);
    } else if (isNumber.test(PR_NUMBER) && !RUN_ID) {
        pullRequest = githubApi(`pulls/${PR_NUMBER}`);
    } else {
        throw new Error("Provide exactly one PR number or build run ID.");
    }

    if (pullRequest) {
        runId = successfulRunFor(pullRequest);
    }

    if (runId) {
        const pages = githubApiPages(`actions/runs/${runId}/artifacts`);
        if (
            pages.some((page) =>
                page.artifacts.some((artifact) => artifact.expired === false),
            )
        ) {
            appendFileSync(GITHUB_OUTPUT, `run-id=${runId}\n`);
            return;
        }
    }

    if (isPush) {
        console.log(
            `No successful package build with artifacts for PR #${pullRequest.number}.`,
        );
        return;
    }

    throw new Error(
        "No successful package build with artifacts for the selected PR or run.",
    );
}

try {
    selectBuild();
} catch (error) {
    console.error(`::error::${error.message}`);
    process.exitCode = 1;
}
