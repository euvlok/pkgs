// The pinned patch keeps staging branches local and blocks PR and issue writes
module.exports = {
	gitAuthor:
		"github-actions[bot] <41898282+github-actions[bot]@users.noreply.github.com>",
	binarySource: "global",
	onboarding: false,
	requireConfig: "required",
	force: {
		baseBranchPatterns: ["master"],
		branchPrefix: "renovate/",
		automerge: true,
		automergeType: "branch",
		platformCommit: "disabled",
		platformAutomerge: false,
		// No remote staging branches exist to receive CI status checks
		ignoreTests: true,
		statusCheckWhen: {
			artifactError: "never",
			minimumReleaseAge: "never",
			mergeConfidence: "never",
		},
		dependencyDashboard: { enabled: false },
		dependencyDashboardApproval: false,
		configWarningReuseIssue: false,
		configMigration: false,
		vulnerabilityAlerts: { enabled: false },
		semanticCommits: "disabled",
		commitMessagePrefix: "deps:",
	},
};
