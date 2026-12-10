import discord
from discord import app_commands
import subprocess
import os
import uuid
import asyncio

TOKEN = "discord bot token"
OBF_DIR = "/data/data/com.termux/files/home/67Fuscator"
LUA = "lua5.1"
TIMEOUT = 120
MAX_INPUT_BYTES = 2 * 1024 * 1024

intents = discord.Intents.default()
client = discord.Client(intents=intents)
tree = app_commands.CommandTree(client)


@tree.command(name="obfuscate", description="Obfuscate a Lua script")
@app_commands.describe(file="Lua file to obfuscate", mode="obfuscate or minify")
@app_commands.choices(mode=[
    app_commands.Choice(name="Obfuscate", value="obfuscate"),
    app_commands.Choice(name="Minify", value="minify"),
])
async def obfuscate(
    interaction: discord.Interaction,
    file: discord.Attachment,
    mode: app_commands.Choice[str] = None
):
    await interaction.response.defer()
    mode_value = mode.value if mode else "obfuscate"

    if file.size > MAX_INPUT_BYTES:
        await interaction.followup.send(
            f"❌ File too large ({file.size} bytes). Max {MAX_INPUT_BYTES}."
        )
        return

    job_id = uuid.uuid4().hex
    in_name = f"{job_id}_in.lua"
    out_name = f"{job_id}_out.lua"
    in_path = os.path.join(OBF_DIR, in_name)
    out_path = os.path.join(OBF_DIR, out_name)

    try:
        await file.save(in_path)

        def run_obf():
            return subprocess.run(
                [LUA, "cli.lua", in_name, out_name, mode_value],
                cwd=OBF_DIR,
                capture_output=True,
                text=True,
                timeout=TIMEOUT
            )

        result = await asyncio.to_thread(run_obf)

        if result.returncode != 0 or not os.path.exists(out_path):
            err = (result.stderr or result.stdout or "unknown error")[-1500:]
            await interaction.followup.send(f"❌ Failed:\n```\n{err}\n```")
            return

        if os.path.getsize(out_path) > 8 * 1024 * 1024:
            await interaction.followup.send(
                "⚠️ Output exceeds 8 MB (non-boosted Discord limit)."
            )
            return

        status = (result.stdout or "").strip().splitlines()
        status_msg = status[-1] if status else f"{mode_value} succeeded"

        await interaction.followup.send(
            content=f"✅ {status_msg}",
            file=discord.File(out_path, filename="output.lua")
        )

    except subprocess.TimeoutExpired:
        await interaction.followup.send(f"❌ Timed out ({TIMEOUT}s).")
    except Exception as e:
        await interaction.followup.send(f"❌ Internal error: `{e}`")
    finally:
        for p in (in_path, out_path):
            try:
                os.remove(p)
            except FileNotFoundError:
                pass


@client.event
async def on_ready():
    await tree.sync()
    print(f"Logged in as {client.user} (id={client.user.id})")


if __name__ == "__main__":
    client.run(TOKEN)
