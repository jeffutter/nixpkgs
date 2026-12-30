// Draws poses and clips of human-muscle-rig by driving its web viewer in headless Chromium.
import { spawn } from "node:child_process";
import { once } from "node:events";
import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, extname, join, resolve } from "node:path";
import { parseArgs } from "node:util";
import { chromium } from "playwright";
import { startServer } from "./serve.mjs";

const SHARE = process.env.MUSCLE_RIG_SHARE;
const VIEWER = join(SHARE, "viewer");
const CREDIT =
  "human-muscle-rig (c) 2026 Robin Neubauer, CC BY 4.0. Adapted from BodyParts3D, " +
  "(c) The Database Center for Life Science, CC BY 4.0";
// Azimuth and elevation in degrees. The figure's left side is at azimuth 90.
const VIEWS = {
  front: [0, 0],
  back: [180, 0],
  left: [90, 0],
  right: [-90, 0],
  top: [0, 89],
  "front-left": [40, 10],
  "front-right": [-40, 10],
  "back-left": [140, 10],
  "back-right": [-140, 10],
};

const HELP = `Draw exercise poses and clips on a muscle figure.

  muscle-rig list [-f moves.json]            poses, clips and muscle groups to choose from
  muscle-rig image NAME [-o out.png]         a pose, or one moment of a clip (.png, .jpg)
  muscle-rig video CLIP [-o out.mp4]         a clip in motion (.mp4, .webm, .gif)
  muscle-rig viewer                          the interactive viewer, to pose by hand and save a file

  -f, --file FILE        a motion file with your own poses and clips
  -o, --out FILE         default: NAME.png or CLIP.mp4 in the current folder
  -v, --view VIEW        ${Object.keys(VIEWS).join(", ")},
                         or AZIMUTH,ELEVATION in degrees (default front-left)
  -s, --size WxH         default 1080x1080
  -b, --body BODY        male or female (default: the file's body, else male)
      --at SECONDS       image: the moment of a clip (default 0)
      --repeat N         video: play the clip N times (default 1)
      --fps N            video: default 30, or 20 for a gif
      --highlight LIST   colour these groups or muscles, comma separated, in place of the working ones
      --plain            no muscle colours
      --dark             dark background

Muscle colours: orange drives the movement, light orange assists, yellow holds, blue is stretched.

Motion files: ${join(SHARE, "docs/integration/motion-files.md")}
Schema:       ${join(SHARE, "schema/motion.schema.json")}
Shared pictures and videos need this credit:
  ${CREDIT}`;

class UserError extends Error {}
const fail = (message) => {
  throw new UserError(message);
};
const readJson = (path) => {
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch (error) {
    return fail(`${path}: ${error.message}`);
  }
};

const number = (name, text, least) => {
  const value = Number(text);
  return text.trim() && value >= least ? value : fail(`--${name} ${text}: a number from ${least} on`);
};

// What there is to draw on a body. The user's file wins over the library, the library over the examples.
function catalogue(body, file) {
  const own = body === "male" ? "" : `.${body}`;
  const meta = readJson(join(VIEWER, "model", `human-muscle-rig${own}.json`));
  const shelf = join(VIEWER, "library", body === "male" ? "" : body);
  const files = readdirSync(shelf).filter((name) => name.endsWith(".json") && name !== "index.json");
  const motions = [...files.map((name) => readJson(join(shelf, name))), ...(file ? [file] : [])];
  const poses = new Map(Object.keys(meta.poses).map((name) => [name, {}]));
  const clips = new Map(meta.clips.map(({ name, duration, loop }) => [name, { duration, loop }]));
  for (const motion of motions) {
    for (const [name, pose] of Object.entries(motion.poses ?? {})) poses.set(name, pose);
    for (const [name, { keys, loop = false }] of Object.entries(motion.clips ?? {}))
      clips.set(name, { duration: keys?.at(-1)?.time, loop });
  }
  return { meta, poses, clips };
}

function list({ meta, poses, clips }) {
  const shown = [...poses].filter(([, pose]) => !pose.step).map(([name]) => name);
  const show = (title, names) => console.log(`${title}\n  ${names.sort().join("\n  ")}\n`);
  show("Poses", shown);
  show(
    "Clips",
    [...clips].map(([name, { duration, loop }]) => `${name} (${duration} s${loop ? ", loops" : ""})`),
  );
  show(
    "Muscle groups",
    meta.groups.map(({ id }) => id),
  );
}

function structuresOf(meta, names) {
  const groups = new Map(meta.groups.map(({ id, structures }) => [id, structures]));
  const known = new Set(meta.structures.map(({ id }) => id));
  const wanted = names.split(",").flatMap((name) => {
    const ids = groups.get(name) ?? [name, `${name}_r`, `${name}_l`].filter((id) => known.has(id));
    return ids.length ? ids : fail(`no muscle or group ${name}: see muscle-rig list`);
  });
  return [...new Set(wanted)];
}

function viewOf(text) {
  const [azimuth, elevation] = VIEWS[text] ?? text.split(",").map(Number);
  if (!Number.isFinite(azimuth) || !(Math.abs(elevation) < 90))
    fail(`--view ${text}: one of ${Object.keys(VIEWS).join(", ")}, or AZIMUTH,ELEVATION`);
  return [azimuth, elevation].map((degrees) => (degrees * Math.PI) / 180);
}

async function withPage({ body, width, height }, draw) {
  const { server, port } = await startServer(0, VIEWER);
  const gpu =
    process.platform === "darwin" ? ["--use-angle=metal"] : ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];
  const browser = await chromium.launch({ args: [...gpu, "--ignore-gpu-blocklist"] });
  try {
    const page = await browser.newPage({ viewport: { width, height }, reducedMotion: "reduce" });
    await page.goto(`http://localhost:${port}/?body=${body}`);
    await page.evaluate(() => window.hmr.ready);
    return await draw(page);
  } finally {
    await browser.close();
    server.close();
  }
}

// Puts a pose or clip on stage and fits the camera to it, a clip to all it moves through.
async function stage(page, { shows, file, fileName, view, highlight, plain, dark }) {
  await page.evaluate(() => window.hmr.setUiVisible(false));
  const shown = await page.evaluate(
    async ({ state, name }) => {
      await window.hmr.setState(state);
      const now = window.hmr.state();
      return (now.clip?.name ?? now.pose)?.split("/").at(-1) === name;
    },
    {
      name: shows.clip?.name ?? shows.pose,
      state: {
        ...(file && { file: { name: fileName, motion: file } }),
        ...shows,
        use: !plain && !highlight,
        stretched: !plain && !highlight,
        theme: dark ? "dark" : "light",
        scene: { floor: "shadow", background: "plain", centre: "off" },
      },
    },
  );
  if (!shown) fail(`${shows.clip?.name ?? shows.pose} cannot be placed; open the file in muscle-rig viewer for the reason`);
  const [azimuth, elevation] = view;
  const flat = Math.cos(elevation);
  const away = [Math.sin(azimuth) * flat, Math.sin(elevation), Math.cos(azimuth) * flat].map((v) => v * 5);
  await page.evaluate((away) => {
    const target = [0, 0.9, 0];
    const position = away.map((v, i) => v + target[i]);
    return window.hmr.setState({ camera: { type: "perspective", position, target, fov: 35 } });
  }, away);
  await page.locator("#view").focus();
  await page.keyboard.press("f"); // the viewer's own "fit"
  // After the fit, which would go to what is highlighted.
  if (highlight) await page.evaluate((ids) => window.hmr.setState({ highlight: ids }), highlight);
}

const picture = async (page, type = "image/png") => {
  const url = await page.evaluate((type) => {
    window.hmr.render();
    return document.querySelector("#view").toDataURL(type, 0.95);
  }, type);
  return Buffer.from(url.slice(url.indexOf(",") + 1), "base64");
};

const CODECS = {
  ".mp4": "-c:v libx264 -crf 18 -preset medium -pix_fmt yuv420p -movflags +faststart".split(" "),
  ".webm": "-c:v libvpx-vp9 -crf 28 -b:v 0 -row-mt 1 -pix_fmt yuv420p".split(" "),
  ".gif": ["-filter_complex", "split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4"],
};

async function film(page, { clip, duration, loop, fps, repeat, out }) {
  const count = Math.max(1, Math.round(duration * fps));
  // The last moment of a loop is its first one again.
  const times = Array.from({ length: loop ? count : count + 1 }, (_, i) => Math.min(i / fps, duration));
  const input = ["-f", "image2pipe", "-c:v", "png", "-framerate", String(fps), "-i", "-"];
  const ffmpeg = spawn(
    "ffmpeg",
    ["-y", "-loglevel", "error", ...input, ...CODECS[extname(out)], "-metadata", `comment=${CREDIT}`, out],
    { stdio: ["pipe", "inherit", "inherit"] },
  );
  const ended = once(ffmpeg, "close");
  ffmpeg.stdin.on("error", () => {}); // ffmpeg says on stderr why it stopped
  const frames = [];
  for (const time of times) {
    await page.evaluate((request) => window.hmr.setPose(request), { clip, time });
    frames.push(await picture(page));
  }
  for (let i = 0; i < repeat; i++)
    for (const frame of frames) if (!ffmpeg.stdin.write(frame)) await Promise.race([once(ffmpeg.stdin, "drain"), ended]);
  ffmpeg.stdin.end();
  const [code] = await ended;
  if (code) fail(`ffmpeg stopped with ${code}`);
}

async function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      file: { type: "string", short: "f" },
      out: { type: "string", short: "o" },
      view: { type: "string", short: "v", default: "front-left" },
      size: { type: "string", short: "s", default: "1080x1080" },
      body: { type: "string", short: "b" },
      at: { type: "string" },
      repeat: { type: "string", default: "1" },
      fps: { type: "string" },
      highlight: { type: "string" },
      plain: { type: "boolean" },
      dark: { type: "boolean" },
      help: { type: "boolean", short: "h" },
    },
  });
  const [command, name, ...rest] = positionals;
  if (values.help || !command) return console.log(HELP);
  if (!["list", "image", "video", "viewer"].includes(command)) fail(`unknown command ${command}: see muscle-rig --help`);
  if (command === "viewer") {
    const { port } = await startServer(0, VIEWER);
    return console.log(`http://localhost:${port}/ (Ctrl-C stops it)`);
  }

  const file = values.file && readJson(values.file);
  const body = values.body ?? file?.body ?? "male";
  if (!["male", "female"].includes(body)) fail(`--body ${body}: male or female`);
  if (file && (file.body ?? "male") !== body) fail(`${values.file} is written for the ${file.body ?? "male"} body`);
  const has = catalogue(body, file);
  if (command === "list") return list(has);

  if (!name || rest.length) fail(`muscle-rig ${command} takes one name: see muscle-rig list`);
  const clip = has.clips.get(name);
  const pose = has.poses.get(name);
  if (command === "video" && !clip) fail(`no clip ${name}: see muscle-rig list`);
  if (!clip && !pose) fail(`no pose or clip ${name}: see muscle-rig list`);
  // The viewer ignores `hang`, which only upstream's pipeline works out.
  if (file && Object.values(file.poses ?? {}).some(({ hang }) => hang?.length))
    console.warn("warning: `hang` has no effect here; give those joints angles");

  const out = resolve(values.out ?? `${name}.${command === "image" ? "png" : "mp4"}`);
  const kinds = command === "image" ? [".png", ".jpg", ".jpeg"] : Object.keys(CODECS);
  if (!kinds.includes(extname(out))) fail(`${out}: ${command} writes ${kinds.join(", ")}`);
  const [, width, height] = values.size.match(/^(\d+)x(\d+)$/)?.map(Number) ?? fail(`--size ${values.size}: WxH, as 1080x1080`);
  if (command === "video" && (width % 2 || height % 2)) fail("--size: a video needs even numbers");
  const time = number("at", values.at ?? "0", 0);
  const repeat = number("repeat", values.repeat, 1);
  const fps = number("fps", values.fps ?? (extname(out) === ".gif" ? "20" : "30"), 1);
  if (clip && time > clip.duration) fail(`--at ${time}: ${name} lasts ${clip.duration} s`);

  const setting = {
    shows: clip ? { clip: { name, time } } : { pose: name },
    file,
    fileName: values.file && basename(values.file),
    view: viewOf(values.view),
    highlight: values.highlight && structuresOf(has.meta, values.highlight),
    plain: values.plain,
    dark: values.dark,
  };
  await withPage({ body, width, height }, async (page) => {
    await stage(page, setting);
    if (command === "video") return film(page, { clip: name, ...clip, fps, repeat, out });
    writeFileSync(out, await picture(page, extname(out) === ".png" ? "image/png" : "image/jpeg"));
  });
  console.log(out);
}

try {
  await main();
} catch (error) {
  // parseArgs and the page explain themselves in a line; anything else keeps its stack.
  const known = error instanceof UserError || error.code?.startsWith("ERR_PARSE_ARGS") || error.name === "Error";
  console.error(known ? `muscle-rig: ${error.message.replace(/^page\.evaluate: (Error: )?/, "").split("\n    at ")[0]}` : error);
  process.exitCode = 1;
}
