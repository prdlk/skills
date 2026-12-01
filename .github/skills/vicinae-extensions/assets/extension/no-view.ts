import { type LaunchProps, LaunchType, showHUD } from "@vicinae/api";
import { showFailure } from "@prdlk/vicinae-kit";

export default async function Command(props: LaunchProps) {
	try {
		// Replace with the command's work. Await everything: the command is
		// unloaded as soon as this function returns.
		if (props.launchType !== LaunchType.Background) await showHUD("Done");
	} catch (error) {
		await showFailure("Command failed", error);
	}
}
