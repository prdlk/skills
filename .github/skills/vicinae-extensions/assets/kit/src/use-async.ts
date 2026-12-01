import {
	type DependencyList,
	useCallback,
	useEffect,
	useRef,
	useState,
} from "react";

export interface AsyncState<T> {
	data: T | undefined;
	error: Error | undefined;
	isLoading: boolean;
	/** Run the function again, keeping the current data until it settles. */
	revalidate: () => void;
}

/**
 * Run an async function when `deps` change and track its result. Results of
 * superseded runs are dropped; data from the last success survives an error.
 */
export function useAsync<T>(
	fn: () => Promise<T>,
	deps: DependencyList,
	options: { initialData?: T; execute?: boolean } = {},
): AsyncState<T> {
	const execute = options.execute ?? true;
	const [data, setData] = useState<T | undefined>(options.initialData);
	const [error, setError] = useState<Error>();
	const [isLoading, setIsLoading] = useState(execute);
	const [attempt, setAttempt] = useState(0);
	const fnRef = useRef(fn);
	fnRef.current = fn;

	useEffect(() => {
		if (!execute) {
			setIsLoading(false);
			return;
		}
		let cancelled = false;
		setIsLoading(true);
		fnRef
			.current()
			.then(
				(value) => {
					if (cancelled) return;
					setData(value);
					setError(undefined);
				},
				(reason: unknown) => {
					if (!cancelled)
						setError(
							reason instanceof Error ? reason : new Error(String(reason)),
						);
				},
			)
			.finally(() => {
				if (!cancelled) setIsLoading(false);
			});
		return () => {
			cancelled = true;
		};
		// biome-ignore lint/correctness/useExhaustiveDependencies: deps are supplied by the caller
	}, [...deps, attempt, execute]);

	const revalidate = useCallback(() => setAttempt((n) => n + 1), []);
	return { data, error, isLoading, revalidate };
}
