import re
import subprocess
import sys
import tempfile
from pathlib import Path

HEADER = """varying float openfl_Alphav;
varying vec4 openfl_ColorMultiplierv;
varying vec4 openfl_ColorOffsetv;
varying vec2 openfl_TextureCoordv;
uniform bool openfl_HasColorTransform;
uniform vec2 openfl_TextureSize;
uniform sampler2D bitmap;
uniform bool hasTransform;
uniform bool hasColorTransform;
vec4 flixel_texture2D(sampler2D source, vec2 coord)
{
	return texture2D(source, coord);
}
"""
RUNTIME = re.compile(r'var\s+(\w+)[^=\n]*=\s*"((?:[^"\\]|\\.)*)"', re.S)
CLASS = re.compile(r"class\s+(\w+)\s+extends\s+FlxShader(.*?)(?=\nclass\s|\Z)", re.S)
SOURCE = re.compile(r"@:glFragmentSource\(\s*(['\"])(.*?)(?<!\\)\1\s*\)", re.S)
UNUSED = {"NtscShader", "ReflectionShader", "BlurShader", "InvertShader", "OverlayShader"}
STRICT_LIMITS = ("nonInductiveForLoops", "whileLoops", "doWhileLoops")


def shaders(path):
    text = path.read_text(encoding="utf-8")
    for match in CLASS.finditer(text):
        source = SOURCE.search(match.group(2))
        if source:
            yield match.group(1), source.group(2)
    if path.name == "RuntimeShaders.hx":
        for match in RUNTIME.finditer(text):
            if "main" in match.group(2):
                yield match.group(1), match.group(2)


def strict_limits():
    limits = subprocess.run(["glslangValidator", "-c"], capture_output=True, text=True, check=True).stdout
    for name in STRICT_LIMITS:
        limits = re.sub(rf"(?m)^{name} \d+", f"{name} 0", limits)
    config = Path(tempfile.gettempdir()) / "mobile-limits.conf"
    config.write_text(limits)
    return str(config)


def validate(source, limits):
    source = re.sub(r"#pragma\s+header", lambda _: HEADER, source.replace("\\'", "'").replace('\\"', '"'), count=1).strip()
    source = "#version 100\nprecision highp float;\n" + source
    with tempfile.NamedTemporaryFile("w", suffix=".frag") as handle:
        handle.write(source)
        handle.flush()
        result = subprocess.run(["glslangValidator", limits, handle.name], capture_output=True, text=True)
    return [line for line in result.stdout.splitlines() if line.startswith("ERROR") and "compilation errors" not in line]


def main():
    failed = 0
    limits = strict_limits()
    for name in sys.argv[1:]:
        path = Path(name)
        for shader, source in shaders(path):
            if shader in UNUSED:
                continue
            errors = validate(source, limits)
            print(f"{path.name}: {shader}: {'failed' if errors else 'ok'}")
            for error in errors[:6]:
                print(f"    {error.split(':', 2)[-1].strip()}")
            failed += bool(errors)
    print(f"{failed} shaders do not work on OpenGL ES")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
