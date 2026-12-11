/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

import { appendFileSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const unregisteredPlatformSuffixes = [
    "-android-a64",
    "-android-x64",
    "-ios-a64",
    "-ios-simulator-a64",
    "-mac",
    "-emscripten-w32",
    "-emscripten-w64",
];

const platformFiles = [
    [/-linux-(?:aarch64|a64)$/, "Linux/BuiltInPackages_linux_aarch64.cmake"],
    [/-linux(?:-x64)?$/, "Linux/BuiltInPackages_linux_x86_64.cmake"],
    [/-mac-(?:arm64|a64)$/, "Mac/BuiltInPackages_mac_arm64.cmake"],
    [/-windows-x64$/, "Windows/BuiltInPackages_windows.cmake"],
];

// Package families can contain hyphens. Find the version, commit, or revision.
const versionPattern = new RegExp(
    String.raw`-(?=v?\d+(?:\.\d|-(?:rev\d+|android|emscripten|ios|linux|mac|windows)\b)`
    + String.raw`|[0-9a-f]{7,40}-rev\d|rev\d+-)`,
    "i",
);

const associationPattern = new RegExp(
    String.raw`^(?<prefix>[ \t]*ly_associate_package[ \t]*\(\s*PACKAGE_NAME\s+)`
    + String.raw`(?<packageName>[^\s()]+)(?<gap>\s+)`
    + String.raw`(?<registration>TARGETS\s+[^()]*?\bPACKAGE_HASH\s+)`
    + String.raw`[0-9a-fA-F]{64}(?=\s*\))`,
    "gm",
);

function registrationPath(packageName) {
    for (const [suffix, path] of platformFiles) {
        if (suffix.test(packageName)) {
            return path;
        }
    }

    const platform = packageName.split("-").at(-1);
    const directory =
        platform === "ios"
            ? "iOS"
            : platform.charAt(0).toUpperCase() + platform.slice(1);
    return `${directory}/BuiltInPackages_${platform}.cmake`;
}

function packageFamily(name) {
    return name.split(versionPattern, 1)[0];
}

function columnWidth(text) {
    let width = 0;
    for (const character of text) {
        width += character === "\t" ? 8 - (width % 8) : 1;
    }
    return width;
}

function updateAssociation(path, packageName, digest) {
    if (
        !/^[A-Za-z0-9_.+-]+$/.test(packageName) ||
        !/^[0-9a-fA-F]{64}$/.test(digest)
    ) {
        throw new Error(`Invalid package name or SHA-256 for '${packageName}'`);
    }

    let text = readFileSync(path, "utf8");
    const family = packageFamily(packageName);
    const matches = [...text.matchAll(associationPattern)].filter(
        (match) => packageFamily(match.groups.packageName) === family,
    );
    const existingPackages = new Set(
        matches.map((match) => match.groups.packageName),
    );

    if (existingPackages.size > 1) {
        throw new Error(
            `Multiple existing packages match ${packageName} in ${path}`,
        );
    }

    if (matches.length === 0) {
        // Keep the target-name convention for first-time registrations.
        const [target] = packageName.split("-", 1);
        const newline = text.includes("\r\n") ? "\r\n" : "\n";
        if (text && !text.endsWith("\n")) {
            text += newline;
        }
        text += `ly_associate_package(PACKAGE_NAME ${packageName} TARGETS ${target} PACKAGE_HASH ${digest})${newline}`;
    } else {
        for (const match of matches.reverse()) {
            const {
                prefix,
                packageName: previousName,
                gap,
                registration,
            } = match.groups;
            let spacing = gap;

            if (packageName.length !== previousName.length && !gap.includes("\n")) {
                const linePrefix = prefix.slice(prefix.lastIndexOf("\n") + 1);
                const targetColumn = columnWidth(linePrefix + previousName + gap);
                spacing = " ".repeat(
                    Math.max(1, targetColumn - columnWidth(linePrefix + packageName)),
                );
            }

            const updated = `${prefix}${packageName}${spacing}${registration}${digest}`;
            text =
                text.slice(0, match.index) +
                updated +
                text.slice(match.index + match[0].length);
        }
    }

    writeFileSync(path, text, "utf8");
}

function updateRegistrations() {
    const { GITHUB_ENV, O3DE_REPO_PATH, UPLOADED_FILES = "" } = process.env;
    let pullRequestPackage = "";

    for (const filename of UPLOADED_FILES.split(",")) {
        if (!filename.endsWith(".tar.xz.SHA256SUMS")) {
            continue;
        }

        const checksum = readFileSync(filename, "utf8").trimEnd();
        const record = /^(\S+)[ \t]+\*([^\r\n]+)\.tar\.xz$/.exec(checksum);
        if (!record) {
            throw new Error(`Invalid package checksum file ${filename}`);
        }

        const [, digest, packageName] = record;
        if (
            unregisteredPlatformSuffixes.some((suffix) => packageName.endsWith(suffix))
        ) {
            continue;
        }

        const path = join(
            O3DE_REPO_PATH,
            "cmake",
            "3rdParty",
            "Platform",
            registrationPath(packageName),
        );
        updateAssociation(path, packageName, digest);
        pullRequestPackage = packageName.split("-", 2).join("-");
    }

    appendFileSync(GITHUB_ENV, `package_name=${pullRequestPackage}\n`);
}

try {
    updateRegistrations();
} catch (error) {
    console.error(`::error::${error.message}`);
    process.exitCode = 1;
}
