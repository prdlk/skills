import { showToast, Toast } from "@vicinae/api";

export { CommandError, type RunOptions, run, searchPath } from "./run";
export { type AsyncState, useAsync } from "./use-async";
export { fetchJson, HttpError } from "./fetch";

/** Failure toast whose message is the error's own message. */
export function showFailure(title: string, error: unknown): Promise<Toast> {
	return showToast({
		style: Toast.Style.Failure,
		title,
		message: error instanceof Error ? error.message : String(error),
	});
}
