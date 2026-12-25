package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;

class SpriteTools
{
	public static function makeSolid(sprite:FlxSprite, width:Float, height:Float, color:FlxColor):FlxSprite
	{
		sprite.makeGraphic(1, 1, color);
		sprite.scale.set(width, height);
		sprite.updateHitbox();
		return sprite;
	}

	#if mobile
	public static function shake(sprite:FlxSprite, value:Float = 0.05, angle:Int = 0, timer:Float = 1):FlxSprite
	{
		sprite.offset.set(FlxG.random.float(-value, value), FlxG.random.float(-value, value));
		sprite.angle = FlxG.random.int(-angle, angle);
		return sprite;
	}
	#end
}
