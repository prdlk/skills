import { Action, ActionPanel, Icon, List } from "@vicinae/api";
import { useAsync } from "@prdlk/vicinae-kit";

interface Item {
	id: string;
	title: string;
}

async function loadItems(): Promise<Item[]> {
	return [{ id: "example", title: "Replace loadItems() with real data" }];
}

export default function Command() {
	const { data = [], error, isLoading, revalidate } = useAsync(loadItems, []);

	return (
		<List isLoading={isLoading} searchBarPlaceholder="Search…">
			{error ? (
				<List.EmptyView
					title="Could not load items"
					description={error.message}
					icon={Icon.Warning}
					actions={
						<ActionPanel>
							<Action
								title="Retry"
								icon={Icon.RotateAntiClockwise}
								onAction={revalidate}
							/>
						</ActionPanel>
					}
				/>
			) : (
				data.map((item) => (
					<List.Item
						key={item.id}
						title={item.title}
						actions={
							<ActionPanel>
								<Action.CopyToClipboard
									title="Copy Title"
									content={item.title}
								/>
								<Action
									title="Reload"
									icon={Icon.RotateAntiClockwise}
									onAction={revalidate}
								/>
							</ActionPanel>
						}
					/>
				))
			)}
		</List>
	);
}
