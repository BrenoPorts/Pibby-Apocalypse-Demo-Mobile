package mobile.io;

import lime.utils.Assets;
import sys.FileStat;
import sys.thread.Mutex;

using StringTools;

class FileSystem
{
	static var files:Map<String, String>;
	static var directories:Map<String, Map<String, Bool>>;
	static var mutex:Mutex = new Mutex();

	public static function normalize(path:String):String
	{
		if (path == null)
			return '';
		path = path.replace('\\', '/');
		var separator:Int = path.indexOf(':');
		if (separator != -1)
			path = path.substr(separator + 1);
		while (path.startsWith('./'))
			path = path.substr(2);
		while (path.contains('//'))
			path = path.replace('//', '/');
		while (path.length > 1 && path.endsWith('/'))
			path = path.substr(0, path.length - 1);
		if (path == '.' || path == '/')
			return '';
		return path;
	}

	public static function buildIndex():Void
	{
		if (files != null)
			return;

		mutex.acquire();
		if (files == null)
		{
			var builtFiles:Map<String, String> = new Map<String, String>();
			var builtDirectories:Map<String, Map<String, Bool>> = new Map<String, Map<String, Bool>>();
			@:privateAccess
			for (name => library in Assets.libraries)
			{
				if (library == null)
					continue;
				var prefix:String = name == null || name == '' || name == 'default' ? '' : name + ':';
				for (id in library.list(null))
				{
					var asset:String = normalize(id);
					var key:String = asset.toLowerCase();
					if (!builtFiles.exists(key) || prefix.length == 0)
						builtFiles.set(key, prefix + id);
					var parent:String = '';
					for (part in asset.split('/'))
					{
						var children:Map<String, Bool> = builtDirectories.get(parent);
						if (children == null)
						{
							children = new Map<String, Bool>();
							builtDirectories.set(parent, children);
						}
						children.set(part, true);
						var folder:String = part.toLowerCase();
						parent = parent.length == 0 ? folder : parent + '/' + folder;
					}
				}
			}
			directories = builtDirectories;
			files = builtFiles;
		}
		mutex.release();
	}

	public static function assetId(path:String):Null<String>
	{
		buildIndex();
		return files.get(normalize(path).toLowerCase());
	}

	public static function resolve(path:String):String
	{
		var id:Null<String> = assetId(path);
		return id == null ? path : id;
	}

	public static function isAssetFile(path:String):Bool
		return assetId(path) != null;

	public static function isAssetDirectory(path:String):Bool
	{
		buildIndex();
		var key:String = normalize(path).toLowerCase();
		return key.length > 0 && !files.exists(key) && directories.exists(key);
	}

	public static function exists(path:String):Bool
		return isAssetFile(path) || isAssetDirectory(path);

	public static function isDirectory(path:String):Bool
		return isAssetDirectory(path);

	public static function readDirectory(path:String):Array<String>
	{
		buildIndex();
		var children:Map<String, Bool> = directories.get(normalize(path).toLowerCase());
		if (children == null)
			return [];
		var result:Array<String> = [for (child in children.keys()) child];
		result.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return result;
	}

	public static function stat(path:String):FileStat
		return sys.FileSystem.stat(path);

	public static function fullPath(relPath:String):String
		return relPath;

	public static function absolutePath(relPath:String):String
		return relPath;

	public static function createDirectory(path:String):Void {}
}
