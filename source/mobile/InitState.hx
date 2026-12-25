package mobile;

import flixel.FlxG;
import flixel.FlxState;
import flixel.addons.transition.FlxTransitionableState;
import flixel.input.gamepad.FlxGamepad;

class InitState extends FlxState
{
	override function create():Void
	{
		super.create();

		FlxG.scaleMode = new FullScreenScaleMode();
		ScreenUtil.init();
		MobileInput.init();

		#if android
		FlxG.android.preventDefaultKeys = [BACK];
		androidmanager.view.Window.keepScreenOn = true;
		androidmanager.view.Window.setLayoutInCutout(true);
		androidmanager.view.Window.immersive = true;
		androidmanager.callback.Callback.init();
		androidmanager.callback.Callback.onPause.add(onAppPause);
		#elseif ios
		lime.system.System.allowScreenTimeout = false;
		FlxG.signals.focusLost.add(onAppPause);
		#end

		FlxG.gamepads.deviceConnected.add(addGamepad);
		try
		{
			hxvlc.util.Handle.init();
		}
		catch (_:Dynamic) {}

		FlxTransitionableState.skipNextTransIn = true;
		FlxTransitionableState.skipNextTransOut = true;
		FlxG.switchState(new TitleState());
	}

	static function addGamepad(gamepad:FlxGamepad):Void
	{
		if (gamepad == null || PlayerSettings.player1 == null)
			return;
		var controls:Controls = PlayerSettings.player1.controls;
		if (!controls.gamepadsAdded.contains(gamepad.id))
			controls.addDefaultGamepad(gamepad.id);
	}

	static function onAppPause():Void
	{
		if (FlxG.save.data != null)
			FlxG.save.flush();
		if (Std.isOfType(FlxG.state, PlayState) && FlxG.state.subState == null)
			MobileInput.inject("pause");
	}
}
