"""
Godot MCP Server — Full Access
Python 3.10+ | FastMCP + WebSocket bridge to Godot editor plugin
Port: 9080 (WebSocket to Godot addon)

Install:
    pip install mcp websockets

Run (stdio mode for Claude Code / Claude Desktop):
    python server.py

Claude Desktop config:
    {
      "mcpServers": {
        "godot": {
          "command": "python",
          "args": ["/path/to/server.py"],
          "env": { "GODOT_HOST": "localhost", "GODOT_PORT": "9080" }
        }
      }
    }
"""

import asyncio
import json
import os
import subprocess
import sys
import time
from typing import Any

import websockets
from mcp.server.fastmcp import FastMCP

# ── Config ────────────────────────────────────────────────────────────────────
GODOT_HOST = os.getenv("GODOT_HOST", "localhost")
GODOT_PORT = int(os.getenv("GODOT_PORT", "9080"))
GODOT_WS = f"ws://{GODOT_HOST}:{GODOT_PORT}"
REQUEST_TIMEOUT = float(os.getenv("GODOT_TIMEOUT", "10"))

mcp = FastMCP("godot-mcp")

# ── WebSocket helper ──────────────────────────────────────────────────────────

async def _send(command: str, params: dict | None = None) -> Any:
    """Send a command to the Godot addon and return its response."""
    payload = {"command": command, "params": params or {}}
    try:
        async with websockets.connect(GODOT_WS, open_timeout=5) as ws:
            await ws.send(json.dumps(payload))
            raw = await asyncio.wait_for(ws.recv(), timeout=REQUEST_TIMEOUT)
            data = json.loads(raw)
            if data.get("status") == "error":
                return f"[Godot error] {data.get('message', 'unknown error')}"
            return data.get("result", data)
    except (ConnectionRefusedError, OSError):
        return (
            "[MCP] Cannot connect to Godot addon. "
            "Make sure the GodotMCP plugin is enabled and the project is open."
        )
    except asyncio.TimeoutError:
        return "[MCP] Godot did not respond in time."
    except Exception as e:
        return f"[MCP] Unexpected error: {e}"


# ══════════════════════════════════════════════════════════════════════════════
#  PROJECT
# ══════════════════════════════════════════════════════════════════════════════

@mcp.tool()
async def get_project_info() -> str:
    """Return Godot project name, version, and main scene."""
    return await _send("get_project_info")


@mcp.tool()
async def list_files(path: str = "res://", extension: str = "") -> str:
    """
    List files inside the Godot project.
    path: res:// directory (default: project root)
    extension: filter by extension, e.g. '.gd', '.tscn', '.tres' (optional)
    """
    return await _send("list_files", {"path": path, "extension": extension})


# ══════════════════════════════════════════════════════════════════════════════
#  SCENE MANAGEMENT
# ══════════════════════════════════════════════════════════════════════════════

@mcp.tool()
async def get_scene_tree() -> str:
    """Return the full scene tree of the currently open scene as JSON."""
    return await _send("get_scene_tree")


@mcp.tool()
async def open_scene(path: str) -> str:
    """
    Open a scene in the Godot editor.
    path: res:// path, e.g. 'res://scenes/Player.tscn'
    """
    return await _send("open_scene", {"path": path})


@mcp.tool()
async def save_scene() -> str:
    """Save the currently open scene."""
    return await _send("save_scene")


@mcp.tool()
async def create_scene(path: str, root_type: str = "Node3D") -> str:
    """
    Create a new scene file with a root node.
    path: res:// save path, e.g. 'res://scenes/Enemy.tscn'
    root_type: Godot class name, e.g. 'Node3D', 'Node2D', 'CharacterBody3D'
    """
    return await _send("create_scene", {"path": path, "root_type": root_type})


# ══════════════════════════════════════════════════════════════════════════════
#  NODE OPERATIONS
# ══════════════════════════════════════════════════════════════════════════════

@mcp.tool()
async def add_node(parent_path: str, node_type: str, node_name: str) -> str:
    """
    Add a node to the scene tree.
    parent_path: NodePath of parent, e.g. '.' or 'Player/Mesh'
    node_type: Godot class, e.g. 'MeshInstance3D', 'CollisionShape3D'
    node_name: Name for the new node
    """
    return await _send("add_node", {
        "parent_path": parent_path,
        "node_type": node_type,
        "node_name": node_name
    })


@mcp.tool()
async def remove_node(node_path: str) -> str:
    """
    Remove a node from the scene tree.
    node_path: NodePath, e.g. 'Player/OldMesh'
    """
    return await _send("remove_node", {"node_path": node_path})


@mcp.tool()
async def get_node_properties(node_path: str) -> str:
    """
    Get all exported properties of a node.
    node_path: NodePath, e.g. 'Player' or 'Player/CollisionShape3D'
    """
    return await _send("get_node_properties", {"node_path": node_path})


@mcp.tool()
async def set_node_property(node_path: str, property: str, value: Any) -> str:
    """
    Set a property on a node.
    node_path: NodePath
    property: property name, e.g. 'position', 'visible', 'speed'
    value: new value (JSON-compatible: number, string, bool, array)
    """
    return await _send("set_node_property", {
        "node_path": node_path,
        "property": property,
        "value": value
    })


@mcp.tool()
async def call_node_method(node_path: str, method: str, args: list | None = None) -> str:
    """
    Call a method on a node.
    node_path: NodePath
    method: method name, e.g. 'play', 'reset', 'set_physics_process'
    args: list of arguments (optional)
    """
    return await _send("call_node_method", {
        "node_path": node_path,
        "method": method,
        "args": args or []
    })


@mcp.tool()
async def get_node_signals(node_path: str) -> str:
    """List all signals available on a node."""
    return await _send("get_node_signals", {"node_path": node_path})


@mcp.tool()
async def connect_signal(
    from_path: str, signal_name: str, to_path: str, method_name: str
) -> str:
    """Connect a signal between two nodes."""
    return await _send("connect_signal", {
        "from_path": from_path,
        "signal_name": signal_name,
        "to_path": to_path,
        "method_name": method_name
    })


# ══════════════════════════════════════════════════════════════════════════════
#  SCRIPT MANAGEMENT
# ══════════════════════════════════════════════════════════════════════════════

@mcp.tool()
async def read_script(path: str) -> str:
    """
    Read the contents of a GDScript file.
    path: res:// path, e.g. 'res://scripts/player.gd'
    """
    return await _send("read_script", {"path": path})


@mcp.tool()
async def write_script(path: str, content: str) -> str:
    """
    Write (create or overwrite) a GDScript file.
    path: res:// path
    content: full GDScript source code as a string
    """
    return await _send("write_script", {"path": path, "content": content})


@mcp.tool()
async def attach_script(node_path: str, script_path: str) -> str:
    """
    Attach an existing script to a node.
    node_path: NodePath in the scene
    script_path: res:// path to the .gd file
    """
    return await _send("attach_script", {
        "node_path": node_path,
        "script_path": script_path
    })


@mcp.tool()
async def execute_gdscript(code: str) -> str:
    """
    Execute arbitrary GDScript in the editor context and return the result.
    Useful for quick tests, property reads, or triggering editor actions.
    code: GDScript snippet, e.g. 'return Engine.get_version_info()'
    """
    return await _send("execute_gdscript", {"code": code})


# ══════════════════════════════════════════════════════════════════════════════
#  EXECUTION
# ══════════════════════════════════════════════════════════════════════════════

@mcp.tool()
async def run_project() -> str:
    """Run the Godot project (press Play)."""
    return await _send("run_project")


@mcp.tool()
async def stop_project() -> str:
    """Stop the running Godot project."""
    return await _send("stop_project")


@mcp.tool()
async def get_debug_output(lines: int = 50) -> str:
    """
    Get recent lines from the Godot output/debugger panel.
    lines: how many recent lines to return (default 50)
    """
    return await _send("get_debug_output", {"lines": lines})


@mcp.tool()
async def get_errors() -> str:
    """Get current errors and warnings from the Godot editor."""
    return await _send("get_errors")


# ══════════════════════════════════════════════════════════════════════════════
#  RESOURCES
# ══════════════════════════════════════════════════════════════════════════════

@mcp.tool()
async def get_resource(path: str) -> str:
    """
    Read a .tres or .res resource file and return its properties.
    path: res:// path to the resource
    """
    return await _send("get_resource", {"path": path})


@mcp.tool()
async def set_resource_property(path: str, property: str, value: Any) -> str:
    """
    Set a property on a saved resource file.
    path: res:// path
    property: property name
    value: new value
    """
    return await _send("set_resource_property", {
        "path": path,
        "property": property,
        "value": value
    })


# ══════════════════════════════════════════════════════════════════════════════
#  EDITOR UTILITIES
# ══════════════════════════════════════════════════════════════════════════════

@mcp.tool()
async def take_screenshot() -> str:
    """
    Take a screenshot of the Godot editor viewport.
    Returns base64-encoded PNG or a file path depending on addon config.
    """
    return await _send("take_screenshot")


@mcp.tool()
async def get_godot_version() -> str:
    """Return the Godot Engine version string."""
    return await _send("get_godot_version")


@mcp.tool()
async def reload_project() -> str:
    """Reload the current Godot project (equivalent to Project > Reload)."""
    return await _send("reload_project")


@mcp.tool()
async def select_node(node_path: str) -> str:
    """
    Select a node in the editor's scene tree panel.
    Useful for visual debugging.
    """
    return await _send("select_node", {"node_path": node_path})


@mcp.tool()
async def ping() -> str:
    """Check if the Godot addon is connected and responding."""
    result = await _send("ping")
    if isinstance(result, str) and result.startswith("[MCP]"):
        return result
    return "✅ Godot addon is connected and responding."


# ══════════════════════════════════════════════════════════════════════════════
#  ENTRY POINT
# ══════════════════════════════════════════════════════════════════════════════

if __name__ == "__main__":
    mcp.run(transport="stdio")
