import { realpathSync } from "node:fs";
import { basename, dirname } from "node:path";
import { debug, notice, summary } from "@actions/core";
import * as Result from "effect/Result";
import { nixCurrentSystem, nixEval, pkgWrapper } from "../nix/nix";
import { nixPath } from "../nix/syntax";
import { run } from "../process/process";
import { REPO_ROOT } from "../repository/repository";
import { runUpdateScript } from "./execution";
import { extractMetadata, type Metadata, slug } from "./metadata";

function writePkgSummary(
	nixFile: string,
	meta: Metadata,
	version?: string,
): void {
	if (!process.env.GITHUB_STEP_SUMMARY) return;
	const items = [`Repository: ${slug(meta)}`];
	if (version !== undefined) items.push(`Version: ${version}`);
	items.push(`File: ${nixFile}`);
	summary
		.addHeading(Bun.escapeHTML(basename(dirname(nixFile))), 3)
		.addList(items.map((item) => Bun.escapeHTML(item)));
}

export function updateOne(
	nixFile: string,
	version?: string,
	subpackages: string[] = [],
): Result.Result<void, string> {
	const absolute = realpathSync(nixFile);
	return pkgWrapper(absolute, (wrapper) => {
		const meta = extractMetadata(wrapper);
		debug(`Updating '${absolute}' for ${slug(meta)}...`);
		notice(`Updating ${slug(meta)}`, { file: absolute });
		return Result.tap(
			runUpdateScript(absolute, wrapper, meta, version, subpackages),
			() => {
				writePkgSummary(absolute, meta, version);
				notice("Package update completed successfully!");
			},
		);
	});
}

export function isUpdateableDerivation(pkgPath: string): boolean {
	return pkgWrapper(
		pkgPath,
		(wrapper) =>
			nixEval(
				`if (import ${nixPath(wrapper)} {}).canUpdate then "yes" else "no"`,
			) === "yes",
	);
}

export function buildPkg(pkgPath: string): boolean {
	return (
		run(
			[
				"nix",
				"build",
				"--impure",
				"--no-link",
				"--print-build-logs",
				"--option",
				"sandbox",
				"true",
				`.#legacyPackages.${nixCurrentSystem()}.${basename(dirname(pkgPath))}`,
			],
			{
				cwd: REPO_ROOT,
				envExtra: { NIXPKGS_ALLOW_UNFREE: "1" },
			},
		).returncode === 0
	);
}
