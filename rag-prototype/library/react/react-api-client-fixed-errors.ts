// ---
// id: react-api-client-fixed-errors
// kind: template
// framework: [react, typescript, fetch]
// title: Typed fetch API client with an ApiError that shows the server's short fixed messages
// when_to_use: Writing the browser-side API client for a small backend (a Worker or REST API) whose errors are short fixed plain-text messages. One call() helper wraps fetch, turns network failure and non-2xx into ApiError with a safe message and status, falls back to a generic line for HTML or long bodies, and exposes predicates like isSlotTaken for the 409 cases the UI handles specially.
// deps: {typescript: ">=5"}
// ---
export class ApiError extends Error {
  readonly status: number | undefined;
  constructor(message: string, status?: number) {
    super(message);
    this.name = "ApiError";
    this.status = status;
  }
}

/** The server's fixed 409 text for a slot someone else has taken. */
export const SLOT_TAKEN_MESSAGE = "that slot is already taken";

export const isSlotTaken = (e: unknown): boolean =>
  e instanceof ApiError && e.status === 409 && e.message === SLOT_TAKEN_MESSAGE;

const MAX_SERVER_MESSAGE = 200;

/** Server errors are short fixed plain text. Anything else gets a generic line. */
async function failure(res: Response): Promise<ApiError> {
  const text = (await res.text().catch(() => "")).trim();
  const fixed = text.length > 0 && text.length <= MAX_SERVER_MESSAGE && !text.startsWith("<");
  return new ApiError(
    fixed ? text : `Something went wrong (error ${res.status}). Please try again.`,
    res.status,
  );
}

async function call(path: string, init?: RequestInit): Promise<Response> {
  let res: Response;
  try {
    res = await fetch(path, init);
  } catch {
    // Never include the underlying error: it can carry URLs.
    throw new ApiError("Could not reach the server. Check your connection and try again.");
  }
  if (!res.ok) throw await failure(res);
  return res;
}

export interface Post {
  id: string;
  title: string;
  slot_at: number;
}

export async function getQueue(): Promise<Post[]> {
  return (await call("/api/queue")).json();
}

export async function queuePost(body: Omit<Post, "id">): Promise<void> {
  await call("/api/posts", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}
