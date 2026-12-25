package mobile;

import haxe.CallStack;
import openfl.Lib;
import openfl.events.UncaughtErrorEvent;

class CrashHandler
{
	public static function init():Void{
		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onUncaughtError);
		#if cpp
		untyped __global__.__hxcpp_set_critical_error_handler(onCriticalError);
		#end
	}

	static function onUncaughtError(event:UncaughtErrorEvent):Void{
		event.preventDefault();
		event.stopImmediatePropagation();
		report(Std.string(event.error), CallStack.exceptionStack(true));
	}

	static function onCriticalError(message:Dynamic):Void{
		report(Std.string(message), CallStack.callStack());
	}

	static function report(message:String, stack:Array<StackItem>):Void{
		var lines:Array<String> = [];
		for(item in stack){
			lines.push(formatItem(item));
		}

		var text:String = "Uncaught Error: " + message + "\n\n" + lines.join("\n");

		try{
			Lib.application.window.alert(text, "Pibby Apocalypse crashed");
		}
		catch(e){}
		Sys.exit(1);
	}

	static function formatItem(item:StackItem):String{
		return switch(item){
			case FilePos(parent, file, line, column): (parent != null ? formatItem(parent) + " " : "") + file + ":" + line;
			case Method(className, method): (className != null ? className + "." : "") + method;
			case LocalFunction(index): "local function #" + index;
			case Module(module): module;
			case CFunction: "C function";
			default: Std.string(item);
		}
	}

}
