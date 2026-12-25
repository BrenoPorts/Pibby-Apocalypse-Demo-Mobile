package mobile.io;

import haxe.io.Bytes;
import openfl.utils.Assets;

class File
{
	public static function getContent(path:String):String
	{
		var id:Null<String> = FileSystem.assetId(path);
		if (id == null)
			throw 'Asset not found: $path';
		return Assets.getText(id);
	}

	public static function getBytes(path:String):Bytes
	{
		var id:Null<String> = FileSystem.assetId(path);
		if (id == null)
			throw 'Asset not found: $path';
		return Assets.getBytes(id);
	}

	public static function saveContent(path:String, content:String):Void {}
}
