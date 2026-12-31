export class HttpError extends Error {
	constructor(
		readonly status: number,
		message: string,
	) {
		super(message);
		this.name = "HttpError";
	}
}

/** fetch with a timeout, an error on non-2xx, and a JSON body. */
export async function fetchJson<T>(
	url: string,
	init: RequestInit & { timeoutMs?: number } = {},
): Promise<T> {
	const { timeoutMs = 15_000, ...rest } = init;
	const response = await fetch(url, {
		...rest,
		signal: rest.signal ?? AbortSignal.timeout(timeoutMs),
	});
	if (!response.ok) {
		const hint =
			response.status === 401 || response.status === 403
				? "credentials rejected; check the extension preferences"
				: response.statusText;
		throw new HttpError(response.status, `${response.status} ${hint}`.trim());
	}
	return (await response.json()) as T;
}
