import { deleteAccount } from "./handler.ts";

const id = "00000000-0000-4000-8000-000000000201";
const other = "00000000-0000-4000-8000-000000000202";
const config = {
  url: "https://profile.example.invalid",
  publicKey: "public-key",
  serviceKey: "service-key",
};
const encoded = (value: unknown) =>
  btoa(JSON.stringify(value)).replaceAll("=", "").replaceAll("+", "-")
    .replaceAll("/", "_");
const token = (aal = "aal1") =>
  `${encoded({ alg: "HS256", typ: "JWT" })}.${
    encoded({ sub: id, aal, exp: Math.floor(Date.now() / 1000) + 600 })
  }.c2ln`;

for (
  const scenario of [
    { label: "missing session", bearer: "", expected: 401 },
    { label: "invalid session", bearer: "invalid", expected: 401 },
    { label: "missing confirmation", confirmation: "", expected: 400 },
    { label: "incorrect password", password: "wrong", expected: 403 },
    { label: "MFA required", mfa: true, expected: 403 },
    { label: "confirmed deletion deletes only the token owner", expected: 200 },
  ]
) {
  Deno.test(scenario.label, async () => {
    const user = {
      id,
      email: "explorer@example.invalid",
      email_confirmed_at: "2025-01-01T00:00:00Z",
      factors: scenario.mfa
        ? [{ status: "verified", factor_type: "totp" }]
        : [],
    };
    const calls: string[] = [];
    const fetcher: typeof fetch = async (input, init) => {
      const request = new Request(input, init);
      const path = new URL(request.url).pathname;
      const auth = request.headers.get("authorization");
      if (path === "/auth/v1/user") {
        return auth === `Bearer ${token()}`
          ? Response.json(user)
          : Response.json({ msg: "Invalid session" }, { status: 401 });
      }
      if (path === "/auth/v1/token") {
        const body = await request.json();
        if (body.password !== "correct" || body.email !== user.email) {
          return Response.json({ msg: "Invalid login" }, { status: 400 });
        }
        return Response.json({
          access_token: token(),
          refresh_token: "test-refresh",
          expires_in: 600,
          token_type: "bearer",
          user,
        });
      }
      if (request.method === "DELETE") {
        calls.push(path);
        if (auth !== `Bearer ${config.serviceKey}`) {
          return Response.json({ msg: "Service authorization required" }, {
            status: 403,
          });
        }
        return Response.json({});
      }
      throw Error(`Unexpected Auth request ${path}`);
    };
    const bearer = scenario.bearer ?? token();
    const response = await deleteAccount(
      new Request(config.url, {
        method: "POST",
        headers: bearer ? { Authorization: `Bearer ${bearer}` } : {},
        body: JSON.stringify({
          confirmation: scenario.confirmation ?? "DELETE",
          password: scenario.password ?? "correct",
          user_id: other,
        }),
      }),
      config,
      fetcher,
    );
    if (response.status !== scenario.expected) {
      throw Error(`Expected ${scenario.expected}, received ${response.status}`);
    }
    const expected = scenario.expected === 200
      ? [`/auth/v1/admin/users/${id}`]
      : [];
    if (calls.join() !== expected.join()) {
      throw Error("Unexpected account deletion");
    }
  });
}
