# Godot MCP Server (Python)

<img src="src/mcp_server_thumbnail.png" width="1280" height="720">

Full-access MCP server for Godot 4 — connects Claude Code or Claude Desktop
directly to the running Godot editor over WebSocket.

## Architecture

```
Claude Code / Claude Desktop
		│  stdio (MCP protocol)
		▼
   server.py  (Python MCP server)
		│  WebSocket  ws://localhost:9080
		▼
  Godot Editor  (addons/godot_mcp/mcp_server.gd)
```

## Installation

### 1. Python server

```bash
pip install mcp websockets
# or use a venv:
python -m venv venv
source venv/bin/activate   # Windows: venv\Scripts\activate
pip install -r requirements.txt
```

### 2. Godot addon

Copy the `addons/godot_mcp/` folder into your Godot project's `addons/` directory.

Then in Godot: **Project → Project Settings → Plugins → GodotMCP → Enable**

The plugin listens on `ws://localhost:9080` automatically when the editor starts.

### 3. Wire up MCP client

**Claude Code** (`~/.claude/claude_desktop_config.json` or `claude_code_config.json`):

```json
{
  "mcpServers": {
    "godot": {
      "command": "python",
      "args": ["/absolute/path/to/server.py"],
      "env": {
        "GODOT_HOST": "localhost",
        "GODOT_PORT": "9080"
      }
    }
  }
}
```

**Claude Desktop**: same config, added to `claude_desktop_config.json`.

---

## Available Tools (25 total)

### Project
| Tool | Description |
|------|-------------|
| `ping` | Check if Godot addon is connected |
| `get_project_info` | Project name, Godot version, main scene |
| `list_files` | Browse project files by path/extension |

### Scene
| Tool | Description |
|------|-------------|
| `get_scene_tree` | Full scene tree as JSON |
| `open_scene` | Open a .tscn file in the editor |
| `save_scene` | Save current scene |
| `create_scene` | Create a new .tscn with a root node |

### Nodes
| Tool | Description |
|------|-------------|
| `add_node` | Add a node to the scene tree |
| `remove_node` | Remove a node |
| `get_node_properties` | Read all exported properties |
| `set_node_property` | Set a property value |
| `call_node_method` | Call any method on a node |
| `get_node_signals` | List available signals |
| `connect_signal` | Connect signals between nodes |

### Scripts
| Tool | Description |
|------|-------------|
| `read_script` | Read a .gd file |
| `write_script` | Create or overwrite a .gd file |
| `attach_script` | Attach a script to a node |
| `execute_gdscript` | Run arbitrary GDScript live in editor |

### Execution
| Tool | Description |
|------|-------------|
| `run_project` | Press Play |
| `stop_project` | Stop playing |
| `get_debug_output` | Get recent output panel lines |
| `get_errors` | Get current editor errors |

### Resources & Editor
| Tool | Description |
|------|-------------|
| `get_resource` | Read .tres/.res properties |
| `set_resource_property` | Update and save a resource property |
| `take_screenshot` | Screenshot the editor viewport |
| `get_godot_version` | Engine version info |
| `reload_project` | Reload project |
| `select_node` | Select a node in the editor panel |

---

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `GODOT_HOST` | `localhost` | Host where Godot addon is running |
| `GODOT_PORT` | `9080` | WebSocket port |
| `GODOT_TIMEOUT` | `10` | Seconds to wait for Godot response |

---

## Tips for Regal Rust

- Use `execute_gdscript` to test physics values on the fly without restarting
- Use `get_debug_output` after `run_project` to catch errors automatically
- `get_node_properties` + `set_node_property` is great for tweaking orb magic system params live
- `select_node` + `take_screenshot` gives visual confirmation of scene changes
