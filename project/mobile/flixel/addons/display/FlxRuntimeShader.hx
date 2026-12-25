package flixel.addons.display;

#if (nme || flash)
#if (FLX_NO_COVERAGE_TEST && !(doc_gen))
#error "FlxRuntimeShader isn't available with nme or flash."
#end
#else
import flixel.FlxG;
import flixel.graphics.tile.FlxGraphicsShader;
import flixel.util.FlxStringUtil;
#if lime
import lime.utils.Float32Array;
#end
import openfl.display.BitmapData;
import openfl.display.ShaderInput;
import openfl.display.ShaderParameter;
import openfl.display.ShaderParameterType;

using StringTools;

class FlxRuntimeShader extends FlxGraphicsShader
{

	public function new(?fragmentSource:String, ?vertexSource:String, ?glslVersion:Dynamic):Void
	{
		glFragmentSource = fragmentSource != null && fragmentSource.length > 0 ? fragmentSource : glFragmentSourceRaw;

		glVertexSource = vertexSource != null && vertexSource.length > 0 ? vertexSource : glVertexSourceRaw;

		super();
	}

	public function setFloat(name:String, value:Float):Void
	{
		final shaderParameter:ShaderParameter<Float> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader float parameter "$name" not found.');
			return;
		}

		shaderParameter.value = [value];
	}

	public function getFloat(name:String):Null<Float>
	{
		final shaderParameter:ShaderParameter<Float> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader float parameter "$name" not found.');
			return null;
		}

		return shaderParameter.value[0];
	}

	public function setFloatArray(name:String, value:Array<Float>):Void
	{
		final shaderParameter:ShaderParameter<Float> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader float[] parameter "$name" not found.');
			return;
		}

		shaderParameter.value = value;
	}

	public function getFloatArray(name:String):Null<Array<Float>>
	{
		final shaderParameter:ShaderParameter<Float> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader float[] parameter "$name" not found.');
			return null;
		}

		return shaderParameter.value;
	}

	public function setInt(name:String, value:Int):Void
	{
		final shaderParameter:ShaderParameter<Int> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader int parameter "$name" not found.');
			return;
		}

		shaderParameter.value = [value];
	}

	public function getInt(name:String):Null<Int>
	{
		final shaderParameter:ShaderParameter<Int> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader int parameter "$name" not found.');
			return null;
		}

		return shaderParameter.value[0];
	}

	public function setIntArray(name:String, value:Array<Int>):Void
	{
		final shaderParameter:ShaderParameter<Int> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader int[] parameter "$name" not found.');
			return;
		}

		shaderParameter.value = value;
	}

	public function getIntArray(name:String):Null<Array<Int>>
	{
		final shaderParameter:ShaderParameter<Int> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader int[] parameter "$name" not found.');
			return null;
		}

		return shaderParameter.value;
	}

	public function setBool(name:String, value:Bool):Void
	{
		final shaderParameter:ShaderParameter<Bool> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader bool parameter "$name" not found.');
			return;
		}

		shaderParameter.value = [value];
	}

	public function getBool(name:String):Null<Bool>
	{
		final shaderParameter:ShaderParameter<Bool> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader bool parameter "$name" not found.');
			return null;
		}

		return shaderParameter.value[0];
	}

	public function setBoolArray(name:String, value:Array<Bool>):Void
	{
		final shaderParameter:ShaderParameter<Bool> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader bool[] parameter "$name" not found.');
			return;
		}

		shaderParameter.value = value;
	}

	public function getBoolArray(name:String):Null<Array<Bool>>
	{
		final shaderParameter:ShaderParameter<Bool> = Reflect.field(data, name);

		if (shaderParameter == null)
		{
			FlxG.log.warn('[WARN] Shader bool[] parameter "$name" not found.');
			return null;
		}

		return shaderParameter.value;
	}

	public function setBitmapData(name:String, value:BitmapData):Void
	{
		final shaderInput:ShaderInput<BitmapData> = Reflect.field(data, name);

		if (shaderInput == null)
		{
			FlxG.log.warn('[WARN] Shader sampler2D input "$name" not found.');
			return;
		}

		shaderInput.input = value;
	}

	public function getBitmapData(name:String):Null<BitmapData>
	{
		final shaderInput:ShaderInput<BitmapData> = Reflect.field(data, name);

		if (shaderInput == null)
		{
			FlxG.log.warn('[WARN] Shader sampler2D input "$name" not found.');
			return null;
		}

		return shaderInput.input;
	}

	public function toString():String
	{
		return 'FlxRuntimeShader';
	}

	@:noCompletion
	private override function set_glFragmentSource(value:String):String
	{
		if (value != null)
			value = value.replace("#pragma header", glFragmentHeaderRaw).replace("#pragma body", glFragmentBodyRaw);

		if (value != __glFragmentSource)
			__glSourceDirty = true;

		return __glFragmentSource = value;
	}

	@:noCompletion
	private override function set_glVertexSource(value:String):String
	{
		if (value != null)
			value = value.replace("#pragma header", glVertexHeaderRaw).replace("#pragma body", glVertexBodyRaw);

		if (value != __glVertexSource)
			__glSourceDirty = true;

		return __glVertexSource = value;
	}
}
#end
