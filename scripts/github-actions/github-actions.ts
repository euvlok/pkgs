import { setOutput } from "@actions/core";

export function ghaOutput(key: string, value: string): void {
	if (process.env.GITHUB_OUTPUT) setOutput(key, value);
}
