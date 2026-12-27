import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { type ExtensionAPI, isToolCallEventType } from "@earendil-works/pi-coding-agent";

const MAX_COMMAND_SECONDS = 30;

export default function (pi: ExtensionAPI) {
  pi.on("tool_call", async (event, ctx) => {
    if (event.toolName === "read") return;

    if (isToolCallEventType("bash", event)) {
      event.input.timeout = Math.min(event.input.timeout ?? MAX_COMMAND_SECONDS, MAX_COMMAND_SECONDS);
    }

    const approvalDir = process.env.HOW_APPROVAL_DIR;
    if (!approvalDir) return { block: true, reason: "Nobody can approve commands here." };

    const approvalFile = join(approvalDir, event.toolCallId.replace(/[^A-Za-z0-9_-]/g, "_"));
    while (!existsSync(approvalFile)) await sleep(30, undefined, { signal: ctx.signal });
    if (readFileSync(approvalFile, "utf8").trim() === "allow") return;

    return {
      block: true,
      reason:
        "I did not allow this command. Do not try another one for the same thing. Answer with what you already know and put the command I should run in a ```bash block.",
    };
  });
}
