import { execFile } from "node:child_process";
import { homedir } from "node:os";
import { delimiter, join } from "node:path";

export class CommandError extends Error {
	constructor(
		message: string,
		readonly command: string,
		readonly code: number | string | null,
		readonly stderr: string,
	) {
		super(message);
		this.name = "CommandError";
	}
}

export interface RunOptions {
	/** Written to stdin; stdin is always closed so the child never waits for input. */
	input?: string;
	timeoutMs?: number;
	maxBuffer?: number;
	cwd?: string;
	/** Directories searched before the defaults, e.g. from an "Additional PATH" preference. */
	extraPath?: string[];
	env?: NodeJS.ProcessEnv;
}

/**
 * PATH for child processes. Vicinae starts extensions without the login shell's
 * PATH, so user-level bin directories have to be added back.
 */
export function searchPath(extra: string[] = []): string {
	const home = homedir();
	const dirs = [
		...extra,
		...(process.env.PATH ?? "").split(delimiter),
		join(home, ".local/bin"),
		join(home, ".local/share/mise/shims"),
		join(home, ".bun/bin"),
		join(home, ".cargo/bin"),
		join(home, "go/bin"),
		"/usr/local/bin",
		"/usr/bin",
		"/bin",
		"/usr/local/sbin",
		"/usr/sbin",
		"/sbin",
	];
	return [...new Set(dirs.filter(Boolean))].join(delimiter);
}

/**
 * Run a program with an argv array (never a shell string) and resolve to stdout.
 * Rejects with a CommandError whose message is ready for a failure toast.
 */
export function run(
	command: string,
	args: string[] = [],
	options: RunOptions = {},
): Promise<string> {
	const path = searchPath(options.extraPath);
	const { promise, resolve, reject } = Promise.withResolvers<string>();
	const child = execFile(
		command,
		args,
		{
			cwd: options.cwd,
			env: { ...process.env, ...options.env, PATH: path },
			encoding: "utf8",
			maxBuffer: options.maxBuffer ?? 16 * 1024 * 1024,
			timeout: options.timeoutMs ?? 30_000,
		},
		(error, stdout, stderr) => {
			if (!error) return resolve(stdout);
			const code = error.code ?? null;
			let message: string;
			if (code === "ENOENT") {
				message = `${command} not found on the PATH Vicinae uses: ${path}`;
			} else if (error.killed || error.signal) {
				message = `${command} timed out or was interrupted (${error.signal ?? "killed"})`;
			} else {
				message = stderr.trim() || error.message;
			}
			reject(new CommandError(message, command, code, stderr));
		},
	);
	child.stdin?.on("error", () => undefined);
	child.stdin?.end(options.input);
	return promise;
}
