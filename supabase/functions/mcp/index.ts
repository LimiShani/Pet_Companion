// Edge Function `mcp`: WeGotPets' MCP server for AI assistants (logic in
// ../_shared/mcp_handler.ts, tools in ../_shared/agent_tools.ts; design in
// docs/ai_access.md).
//
// Endpoints (all under the function's URL):
//   POST /                                   MCP over Streamable HTTP (stateless)
//   GET  /.well-known/oauth-protected-resource  who the authorization server is
//   POST /api/<tool>                         the same tools as plain JSON
//
// Every call carries `Authorization: Bearer <access token>` issued by
// Supabase Auth's OAuth 2.1 server for the signed-in owner; the token is
// forwarded to PostgREST unchanged, so row level security and the agent_*
// functions (0039_ai_access.sql) decide everything.
//
// Environment (Supabase function secrets):
//   SUPABASE_URL, SUPABASE_ANON_KEY   provided by Supabase
//   MCP_PUBLIC_URL                    optional; where the function is reachable
//                                     (default <SUPABASE_URL>/functions/v1/mcp)

import { createMcpHandler } from '../_shared/mcp_handler.ts';

const env = (name: string): string => Deno.env.get(name) ?? '';

const url = env('SUPABASE_URL');

Deno.serve(createMcpHandler({
  url,
  anonKey: env('SUPABASE_ANON_KEY'),
  publicUrl: env('MCP_PUBLIC_URL') || `${url}/functions/v1/mcp`,
}));
