package mobile;

import flixel.FlxG;
import flixel.graphics.FlxGraphic;
import hxvlc.flixel.FlxVideoSprite;

class VideoPlayer extends FlxVideoSprite
{
	public var finishCallback:Void->Void;

	var loaded:Bool = false;

	public function new(path:String)
	{
		super();
		scrollFactor.set();
		visible = false;
		if (bitmap == null)
			return;
		bitmap.onFormatSetup.add(fitScreen);
		bitmap.onEndReached.add(finish);
		bitmap.onEncounteredError.add((_) -> finish());
		try
		{
			loaded = load(mobile.io.File.getBytes(path));
		}
		catch (_:Dynamic) {}
	}

	function fitScreen():Void
	{
		if (frameWidth <= 1 || frameHeight <= 1)
			return;
		var ratio:Float = Math.max(FlxG.width / frameWidth, FlxG.height / frameHeight);
		scale.set(ratio, ratio);
		updateHitbox();
		screenCenter();
	}

	public function start():Void
	{
		visible = true;
		if (!loaded || !play())
			finish();
	}

	function finish():Void
	{
		visible = false;
		var callback:Void->Void = finishCallback;
		finishCallback = null;
		if (callback != null)
			callback();
	}

	override function destroy():Void
	{
		finishCallback = null;
		super.destroy();
	}
}
