package options;

import mobile.Haptics;

class MobileOptionsSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = 'Mobile Options';
		rpcTitle = 'Mobile Options Menu';

		var option:Option = new Option('Haptics',
			'Choose when the device vibrates.',
			'hapticsMode',
			'string',
			Haptics.MODE_ALL,
			Haptics.MODES);
		option.onChange = () -> Haptics.preview();
		addOption(option);

		var option:Option = new Option('Haptics Intensity',
			'How strong the vibration is.',
			'hapticsIntensity',
			'float',
			1);
		option.minValue = Haptics.MIN_INTENSITY;
		option.maxValue = Haptics.MAX_INTENSITY;
		option.changeValue = 0.1;
		option.scrollSpeed = 1;
		option.decimals = 1;
		option.displayFormat = '%vx';
		option.onChange = () -> Haptics.preview();
		addOption(option);

		var option:Option = new Option('Note Offset',
			'Raise it if your headphones play the music late.',
			'noteOffset',
			'int',
			0);
		option.minValue = 0;
		option.maxValue = 500;
		option.scrollSpeed = 60;
		option.displayFormat = '%vms';
		addOption(option);

		super();
	}
}
