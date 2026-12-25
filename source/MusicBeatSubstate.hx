package;

import Conductor.BPMChangeEvent;
import flixel.FlxG;
import flixel.FlxSubState;
import flixel.FlxBasic;
import flixel.FlxSprite;

class MusicBeatSubstate extends FlxSubState
{
	public function new()
	{
		super();
	}

	private var lastBeat:Float = 0;
	private var lastStep:Float = 0;

	private var curStep:Int = 0;
	private var curBeat:Int = 0;

	private var curDecStep:Float = 0;
	private var curDecBeat:Float = 0;
	private var controls(get, never):Controls;

	#if mobile
	public var mobileCamera:flixel.FlxCamera;
	public var backButton:mobile.MobileButton;

	public function addMobileCamera():flixel.FlxCamera
	{
		if (mobileCamera == null)
			mobileCamera = MobileControls.createCamera();
		return mobileCamera;
	}

	public function addBackButton():mobile.MobileButton
	{
		if (backButton != null)
			return backButton;
		backButton = MobileControls.createBackButton(this, addMobileCamera());
		add(backButton);
		return backButton;
	}

	public function addMenuControls():Void
	{
		MobileInput.addSwipeState(this);
		addBackButton();
	}

	override function destroy():Void
	{
		MobileInput.removeSwipeState(this);
		MobileControls.destroyCamera(mobileCamera);
		mobileCamera = null;
		super.destroy();
	}
	#end

	inline function get_controls():Controls
		return PlayerSettings.player1.controls;

	override function create() {
		FlxSprite.defaultAntialiasing = ClientPrefs.globalAntialiasing;
		
		super.create();
	}

	override function update(elapsed:Float)
	{
		//everyStep();
		var oldStep:Int = curStep;

		updateCurStep();
		updateBeat();

		if (oldStep != curStep && curStep > 0)
			stepHit();


		super.update(elapsed);
	}

	private function updateBeat():Void
	{
		curBeat = Math.floor(curStep / 4);
		curDecBeat = curDecStep/4;
	}

	private function updateCurStep():Void
	{
		var lastChange = Conductor.getBPMFromSeconds(Conductor.songPosition);

		var shit = ((Conductor.songPosition - ClientPrefs.noteOffset) - lastChange.songTime) / lastChange.stepCrochet;
		curDecStep = lastChange.stepTime + shit;
		curStep = lastChange.stepTime + Math.floor(shit);
	}

	public function stepHit():Void
	{
		if (curStep % 4 == 0)
			beatHit();
	}

	public function beatHit():Void
	{
		//do literally nothing dumbass
	}
}
