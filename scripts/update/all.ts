import { basename, dirname } from "node:path";
import { error, group, notice, summary, warning } from "@actions/core";
import * as Result from "effect/Result";
import { ghaOutput } from "../github-actions/github-actions";
import { ExitError } from "../process/process";
import { BY_NAME, packageFiles } from "../repository/repository";
import { buildPkg, isUpdateableDerivation, updateOne } from "./package";
import {
	commitPkg,
	pkgHasChanges,
	requireCleanWorktree,
	restorePackage,
} from "./worktree";

export async function cmdAll(
	byName = BY_NAME,
	version?: string,
): Promise<void> {
	if (!Bun.which("nix") || !Bun.which("git")) {
		error("nix and git must be on PATH");
		throw new ExitError();
	}
	requireCleanWorktree();
	const updated: string[] = [];
	const failed: string[] = [];
	for (const nixFile of packageFiles(byName)) {
		const pkgDir = dirname(nixFile);
		const name = basename(pkgDir);
		await group(`Updating ${name}`, async () => {
			if (!isUpdateableDerivation(nixFile)) {
				notice(`Skipping ${name} (no update source for this platform)`, {
					file: nixFile,
				});
				return;
			}
			const result = Result.gen(function* () {
				yield* updateOne(nixFile, version);
				if (!pkgHasChanges(pkgDir)) {
					notice(`No changes for ${name}`, { file: nixFile });
					return;
				}
				if (!buildPkg(nixFile))
					return yield* Result.fail(`Build failed for ${name} after update`);
				if (commitPkg(name, pkgDir)) {
					updated.push(`${name}|${pkgDir}`);
					notice(`Updated ${name} successfully and build verified`);
				}
			});
			if (Result.isFailure(result)) {
				warning(result.failure, { file: nixFile });
				restorePackage(pkgDir);
				failed.push(name);
			}
		});
	}
	const packages = updated.join("\n");
	ghaOutput("has_changes", String(updated.length > 0));
	ghaOutput("updated_packages", packages);
	if (!process.env.GITHUB_STEP_SUMMARY) return;
	if (updated.length)
		summary
			.addHeading("Updated packages", 3)
			.addCodeBlock(Bun.escapeHTML(packages));
	if (failed.length)
		summary
			.addHeading("Failed updates", 3)
			.addList(failed.map((name) => Bun.escapeHTML(name)));
	else if (!updated.length)
		summary
			.addHeading("No changes detected", 3)
			.addRaw("All packages are up to date.", true);
}
