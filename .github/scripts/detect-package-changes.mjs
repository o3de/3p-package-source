/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

import { execFileSync, spawnSync } from "node:child_process";
import { appendFileSync } from "node:fs";
import { isDeepStrictEqual } from "node:util";

const { BASE_SHA, HEAD_SHA, GITHUB_EVENT_NAME, GITHUB_OUTPUT } = process.env;
const manifestPrefix = "package_build_list_host_";
const manifestSuffix = ".json";

const hostRunners = new Map([
    ["darwin", "macos-15-intel"],
    ["darwin-arm64", "macos-15"],
    ["linux", "ubuntu-22.04"],
    ["linux-aarch64", "ubuntu-22.04-arm"],
    ["windows", "windows-2022"],
]);

function git(...args) {
    return execFileSync("git", args, { encoding: "utf8" });
}

function readManifest(revision, path) {
    return JSON.parse(git("show", `${revision}:${path}`));
}

function changedPackages(previous, current) {
    const packages = new Set();

    for (const section of ["build_from_source", "build_from_folder"]) {
        for (const [name, value] of Object.entries(current[section] ?? {})) {
            if (
                name &&
                !isDeepStrictEqual(value, previous[section]?.[name] ?? null)
            ) {
                packages.add(name);
            }
        }
    }

    return [...packages].sort();
}

const isPush = GITHUB_EVENT_NAME === "push";
const base = isPush ? BASE_SHA : git("merge-base", BASE_SHA, HEAD_SHA).trim();

function changedManifests() {
    // The first push to a branch has no previous tip.
    if (isPush && /^0+$/.test(base)) {
        return [];
    }

    return git(
        "diff",
        "--name-only",
        "-z",
        "--no-renames",
        "--diff-filter=AM",
        base,
        HEAD_SHA,
        "--",
        `:(top,glob)${manifestPrefix}*${manifestSuffix}`,
    )
        .split("\0")
        .filter(Boolean);
}

const packages = new Map();

for (const path of changedManifests()) {
    const platform = path.slice(manifestPrefix.length, -manifestSuffix.length);
    const hostRunner = hostRunners.get(platform);
    if (!hostRunner) {
        continue;
    }

    const existsAtBase = spawnSync("git", ["cat-file", "-e", `${base}:${path}`]).status === 0;
    const previous = existsAtBase ? readManifest(base, path) : {};
    const current = readManifest(HEAD_SHA, path);

    for (const name of changedPackages(previous, current)) {
        if (packages.has(name)) {
            continue;
        }

        const os = /-linux-(aarch64|a64)$/.test(name)
            ? hostRunners.get("linux-aarch64")
            : hostRunner;
        console.log(`Build ${name} on ${os}`);
        packages.set(name, { package: name, os });
    }
}

const matrix = { include: [...packages.values()] };
appendFileSync(GITHUB_OUTPUT, `matrix=${JSON.stringify(matrix)}\n`);
