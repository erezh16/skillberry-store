"""Connect to a vMCP server as an MCP client, list its tools and call one.

Usage: python vmcp_probe.py <sse-url> <tool-name>

Prints two lines, `tools: <names>` and `call: <result text>`. Run it with the
repo's virtualenv Python, which has the `mcp` package.
"""

import asyncio
import sys

from mcp import ClientSession
from mcp.client.sse import sse_client


async def main(url: str, tool: str) -> int:
    async with sse_client(url) as (read, write):
        async with ClientSession(read, write) as session:
            await session.initialize()
            tools = [t.name for t in (await session.list_tools()).tools]
            print("tools:", ", ".join(tools) or "(none)")
            if tool not in tools:
                print("call: (tool not served)")
                return 1
            result = await session.call_tool(tool, {})
            text = " ".join(c.text for c in result.content if getattr(c, "text", None))
            print("call:", text or "(no text)")
            return 1 if result.isError else 0


if __name__ == "__main__":
    sys.exit(asyncio.run(main(sys.argv[1], sys.argv[2])))
