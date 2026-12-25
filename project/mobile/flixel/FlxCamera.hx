package flixel;

import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.DisplayObject;
import openfl.display.Graphics;
import openfl.display.Sprite;
import openfl.geom.ColorTransform;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.tile.FlxDrawBaseItem;
import flixel.graphics.tile.FlxDrawQuadsItem;
import flixel.graphics.tile.FlxDrawTrianglesItem;
import flixel.math.FlxMath;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxAssets.FlxShader;
import flixel.util.FlxAxes;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;
import flixel.util.FlxSpriteUtil;
import openfl.Vector;
import openfl.display.BlendMode;
import openfl.filters.BitmapFilter;

using flixel.util.FlxColorTransformUtil;

class FlxCamera extends FlxBasic
{

	public static var defaultZoom:Float = 1.0;

	@:allow(flixel.FlxBasic.get_cameras)
	@:allow(flixel.FlxBasic.get_camera)
	@:allow(flixel.system.frontEnds.CameraFrontEnd)
	@:allow(flixel.group.FlxTypedGroup.draw)
	static var _defaultCameras:Array<FlxCamera>;

	public var x(default, set):Float = 0;

	public var y(default, set):Float = 0;

	public var scaleX(default, null):Float = 0;

	public var scaleY(default, null):Float = 0;

	public var totalScaleX(default, null):Float;

	public var totalScaleY(default, null):Float;

	public var style:FlxCameraFollowStyle;

	public var target:FlxObject;

	public var targetOffset(default, null):FlxPoint = FlxPoint.get();

	public var followLerp:Float = 1.0;

	public var scrollAngle(default, set):Float;

	public var shakeMatrixFix:Bool = true;

	public var fxActive:Bool = true;

	public var followActive:Bool = true;

	public var deadzone:FlxRect;

	public var minScrollX:Null<Float>;

	public var maxScrollX:Null<Float>;

	public var minScrollY:Null<Float>;

	public var maxScrollY:Null<Float>;

	public var scroll:FlxPoint = FlxPoint.get();

	public var buffer:BitmapData;

	public var bgColor:FlxColor;

	public var screen:FlxSprite;

	public var useBgAlphaBlending:Bool = false;

	public var flashSprite:Sprite = new Sprite();

	public var pixelPerfectRender:Bool;

	public var pixelPerfectShake:Null<Bool> = null;

	public var width(default, set):Int = 0;

	public var height(default, set):Int = 0;

	public var zoom(default, set):Float;

	public var viewMarginX(default, null):Float;

	public var viewMarginY(default, null):Float;

	public var viewMarginLeft(get, never):Float;

	public var viewMarginTop(get, never):Float;

	public var viewMarginRight(get, never):Float;

	public var viewMarginBottom(get, never):Float;

	public var viewWidth(get, never):Float;

	public var viewHeight(get, never):Float;

	public var viewX(get, never):Float;

	public var viewY(get, never):Float;

	public var viewLeft(get, never):Float;

	public var viewTop(get, never):Float;

	public var viewRight(get, never):Float;

	public var viewBottom(get, never):Float;

	var _blitMatrix:FlxMatrix = new FlxMatrix();

	var _useBlitMatrix:Bool = false;

	public var alpha(default, set):Float = 1;

	public var angle(default, set):Float = 0;

	public var color(default, set):FlxColor = FlxColor.WHITE;

	public var antialiasing(default, set):Bool = false;

	public var followLead(default, null):FlxPoint = FlxPoint.get();

	public var filtersEnabled:Bool = true;

	var _flashRect:Rectangle;

	var _flashPoint:Point = new Point();

	var _flashOffset:FlxPoint = FlxPoint.get();

	var _fxFlashColor:FlxColor = FlxColor.TRANSPARENT;

	var _fxFlashDuration:Float = 0;

	var _fxFlashComplete:Void->Void = null;

	var _fxFlashAlpha:Float = 0;

	var _fxFadeColor:FlxColor = FlxColor.TRANSPARENT;

	var _lastTargetPosition:FlxPoint;

	var _scrollTarget:FlxPoint = FlxPoint.get();

	var _fxFadeDuration:Float = 0;

	var _fxFadeIn:Bool = false;

	var _fxFadeComplete:Void->Void = null;

	var _fxFadeAlpha:Float = 0;

	var _fxShakeIntensity:Float = 0;

	var _fxShakeDuration:Float = 0;

	var _fxShakeComplete:Void->Void;

	var _fxShakeAxes:FlxAxes = XY;

	var _point:FlxPoint = FlxPoint.get();

	public var filters:Null<Array<BitmapFilter>> = null;

	public var initialZoom(default, null):Float = 1;

	var _fill:BitmapData;

	var _flashBitmap:Bitmap;

	var _scrollRect:Sprite = new Sprite();

	var _bounds:FlxRect = FlxRect.get();

	public var canvas:Sprite;

	#if FLX_DEBUG

	public var debugLayer:Sprite;
	#end

	var _helperMatrix:FlxMatrix = new FlxMatrix();

	@:noCompletion
	var _sinAngle:Float = 0;

	@:noCompletion
	var _cosAngle:Float = 1;

	public static var idleShaders:Array<openfl.display.Shader> = [];

	public var fillZoom(default, set):Float = 1;
	public var flashTarget:FlxCamera;

	public var baseX(default, set):Float = 0;
	public var baseY(default, set):Float = 0;

	function set_fillZoom(value:Float):Float
	{
		fillZoom = value;
		zoom = zoom;
		return value;
	}

	function set_baseX(value:Float):Float
	{
		baseX = value;
		updateFlashSpritePosition();
		updateScrollRect();
		return value;
	}

	function set_baseY(value:Float):Float
	{
		baseY = value;
		updateFlashSpritePosition();
		updateScrollRect();
		return value;
	}

	function getActiveFilters():Array<BitmapFilter>
	{
		if (!filtersEnabled || filters == null || filters.length == 0)
			return null;
		if (idleShaders.length == 0)
			return filters;
		var active:Array<BitmapFilter> = [
			for (filter in filters)
				if (!Std.isOfType(filter, openfl.filters.ShaderFilter) || !idleShaders.contains(cast(filter, openfl.filters.ShaderFilter).shader)) filter
		];
		return active.length == 0 ? null : active;
	}

	@:noCompletion
	var _filterMap:Map<String, BitmapFilter> = new Map<String, BitmapFilter>();

	var _helperPoint:Point = new Point();

	var _currentDrawItem:FlxDrawBaseItem<Dynamic>;

	var _headOfDrawStack:FlxDrawBaseItem<Dynamic>;

	var _headTiles:FlxDrawQuadsItem;

	var _headTriangles:FlxDrawTrianglesItem;

	static var _storageTilesHead:FlxDrawQuadsItem;

	static var _storageTrianglesHead:FlxDrawTrianglesItem;

	static var drawVertices:Vector<Float> = new Vector<Float>();

	static var trianglesSprite:Sprite = new Sprite();

	static var renderPoint:FlxPoint = FlxPoint.get();

	static var renderRect:FlxRect = FlxRect.get();

	@:noCompletion
	public function startQuadBatch(graphic:FlxGraphic, colored:Bool, hasColorOffsets:Bool = false, ?blend:BlendMode, smooth:Bool = false, ?shader:FlxShader)
	{
		#if FLX_RENDER_TRIANGLE
		return startTrianglesBatch(graphic, smooth, colored, blend);
		#else
		var itemToReturn = null;

		if (_currentDrawItem != null
			&& _currentDrawItem.type == FlxDrawItemType.TILES
			&& _headTiles.graphics == graphic
			&& _headTiles.colored == colored
			&& _headTiles.hasColorOffsets == hasColorOffsets
			&& _headTiles.blend == blend
			&& _headTiles.antialiasing == smooth
			&& _headTiles.shader == shader)
		{
			return _headTiles;
		}

		if (_storageTilesHead != null)
		{
			itemToReturn = _storageTilesHead;
			var newHead = _storageTilesHead.nextTyped;
			itemToReturn.reset();
			_storageTilesHead = newHead;
		}
		else
		{
			itemToReturn = new FlxDrawQuadsItem();
		}

		if (graphic.isDestroyed)
			throw 'Cannot queue ${graphic.key}. This sprite was destroyed.';

		itemToReturn.graphics = graphic;
		itemToReturn.antialiasing = smooth;
		itemToReturn.colored = colored;
		itemToReturn.hasColorOffsets = hasColorOffsets;
		itemToReturn.blend = blend;
		itemToReturn.shader = shader;

		itemToReturn.nextTyped = _headTiles;
		_headTiles = itemToReturn;

		if (_headOfDrawStack == null)
		{
			_headOfDrawStack = itemToReturn;
		}

		if (_currentDrawItem != null)
		{
			_currentDrawItem.next = itemToReturn;
		}

		_currentDrawItem = itemToReturn;

		return itemToReturn;
		#end
	}

	@:noCompletion
	public function startTrianglesBatch(graphic:FlxGraphic, smoothing:Bool = false, isColored:Bool = false, ?blend:BlendMode, ?hasColorOffsets:Bool, ?shader:FlxShader):FlxDrawTrianglesItem
	{
		if (_currentDrawItem != null
			&& _currentDrawItem.type == FlxDrawItemType.TRIANGLES
			&& _headTriangles.graphics == graphic
			&& _headTriangles.antialiasing == smoothing
			&& _headTriangles.colored == isColored
			&& _headTriangles.blend == blend
			&& _headTriangles.hasColorOffsets == hasColorOffsets
			&& _headTriangles.shader == shader
			)
		{
			return _headTriangles;
		}

		return getNewDrawTrianglesItem(graphic, smoothing, isColored, blend, hasColorOffsets, shader);
	}

	@:noCompletion
	public function getNewDrawTrianglesItem(graphic:FlxGraphic, smoothing:Bool = false, isColored:Bool = false, ?blend:BlendMode, ?hasColorOffsets:Bool, ?shader:FlxShader):FlxDrawTrianglesItem
	{
		var itemToReturn:FlxDrawTrianglesItem = null;

		if (_storageTrianglesHead != null)
		{
			itemToReturn = _storageTrianglesHead;
			var newHead:FlxDrawTrianglesItem = _storageTrianglesHead.nextTyped;
			itemToReturn.reset();
			_storageTrianglesHead = newHead;
		}
		else
		{
			itemToReturn = new FlxDrawTrianglesItem();
		}

		itemToReturn.graphics = graphic;
		itemToReturn.antialiasing = smoothing;
		itemToReturn.colored = isColored;
		itemToReturn.blend = blend;
		itemToReturn.hasColorOffsets = hasColorOffsets;
		itemToReturn.shader = shader;

		itemToReturn.nextTyped = _headTriangles;
		_headTriangles = itemToReturn;

		if (_headOfDrawStack == null)
		{
			_headOfDrawStack = itemToReturn;
		}

		if (_currentDrawItem != null)
		{
			_currentDrawItem.next = itemToReturn;
		}

		_currentDrawItem = itemToReturn;

		return itemToReturn;
	}

	@:allow(flixel.system.frontEnds.CameraFrontEnd)
	function clearDrawStack():Void
	{
		var currTiles = _headTiles;
		var newTilesHead;

		while (currTiles != null)
		{
			newTilesHead = currTiles.nextTyped;
			currTiles.reset();
			currTiles.nextTyped = _storageTilesHead;
			_storageTilesHead = currTiles;
			currTiles = newTilesHead;
		}

		var currTriangles:FlxDrawTrianglesItem = _headTriangles;
		var newTrianglesHead:FlxDrawTrianglesItem;

		while (currTriangles != null)
		{
			newTrianglesHead = currTriangles.nextTyped;
			currTriangles.reset();
			currTriangles.nextTyped = _storageTrianglesHead;
			_storageTrianglesHead = currTriangles;
			currTriangles = newTrianglesHead;
		}

		_currentDrawItem = null;
		_headOfDrawStack = null;
		_headTiles = null;
		_headTriangles = null;
	}

	@:allow(flixel.system.frontEnds.CameraFrontEnd)
	function render():Void
	{
		flashSprite.filters = getActiveFilters();

		if (FlxG.renderTile)
		{
			canvas.transform.matrix = __get__rotated__matrix();
		}

		var currItem:FlxDrawBaseItem<Dynamic> = _headOfDrawStack;
		while (currItem != null)
		{
			currItem.render(this);
			currItem = currItem.next;
		}
	}

	public function drawPixels(?frame:FlxFrame, ?pixels:BitmapData, matrix:FlxMatrix, ?transform:ColorTransform, ?blend:BlendMode, ?smoothing:Bool = false,
			?shader:FlxShader):Void
	{
		if (FlxG.renderBlit)
		{
			_helperMatrix.copyFrom(matrix);

			if (_useBlitMatrix)
			{
				_helperMatrix.concat(_blitMatrix);
				buffer.draw(pixels, _helperMatrix, null, null, null, (smoothing || antialiasing));
			}
			else
			{
				_helperMatrix.translate(-viewMarginLeft, -viewMarginTop);
				buffer.draw(pixels, _helperMatrix, null, blend, null, (smoothing || antialiasing));
			}
		}
		else
		{
			var isColored = (transform != null #if !html5 && transform.hasRGBMultipliers() #end);
			var hasColorOffsets:Bool = (transform != null && transform.hasRGBAOffsets());

			#if FLX_RENDER_TRIANGLE
			final drawItem:FlxDrawTrianglesItem = startTrianglesBatch(frame.parent, smoothing, isColored, blend, hasColorOffsets, shader);
			#else
			final drawItem:FlxDrawQuadsItem = startQuadBatch(frame.parent, isColored, hasColorOffsets, blend, smoothing, shader);
			#end
			if (angle != 0)
			{
				_helperMatrix.copyFrom(matrix);
				rotateHelperMatrix();
				drawItem.addQuad(frame, _helperMatrix, transform);
			}
			else
				drawItem.addQuad(frame, matrix, transform);
		}
	}

	public function copyPixels(?frame:FlxFrame, ?pixels:BitmapData, ?sourceRect:Rectangle, destPoint:Point, ?transform:ColorTransform, ?blend:BlendMode,
			?smoothing:Bool = false, ?shader:FlxShader):Void
	{
		if (FlxG.renderBlit)
		{
			if (pixels != null)
			{
				if (_useBlitMatrix)
				{
					_helperMatrix.identity();
					_helperMatrix.translate(destPoint.x, destPoint.y);
					_helperMatrix.concat(_blitMatrix);
					buffer.draw(pixels, _helperMatrix, null, null, null, (smoothing || antialiasing));
				}
				else
				{
					_helperPoint.x = destPoint.x - Std.int(viewMarginLeft);
					_helperPoint.y = destPoint.y - Std.int(viewMarginTop);
					buffer.copyPixels(pixels, sourceRect, _helperPoint, null, null, true);
				}
			}
			else if (frame != null)
			{
				frame.paint(buffer, destPoint, true);
			}
		}
		else
		{
			_helperMatrix.identity();
			_helperMatrix.translate(destPoint.x + frame.offset.x, destPoint.y + frame.offset.y);

			var isColored = (transform != null && transform.hasRGBMultipliers());
			var hasColorOffsets:Bool = (transform != null && transform.hasRGBAOffsets());

			#if FLX_RENDER_TRIANGLE
			final drawItem:FlxDrawTrianglesItem = startTrianglesBatch(frame.parent, smoothing, isColored, blend, hasColorOffsets, shader);
			#else
			final drawItem:FlxDrawQuadsItem = startQuadBatch(frame.parent, isColored, hasColorOffsets, blend, smoothing, shader);
			#end
			if (angle != 0)
				rotateHelperMatrix();
			drawItem.addQuad(frame, _helperMatrix, transform);
		}
	}

	inline function rotateHelperMatrix():Void
	{
		_helperMatrix.translate(-width / 2, -height / 2);
		_helperMatrix.rotateWithTrig(_cosAngle, _sinAngle);
		_helperMatrix.translate(width / 2, height / 2);
	}

	public function setFilters(filters:Array<BitmapFilter>):Void
	{
		this.filters = filters;
	}

	public function pushFilter(tag:String, filter:BitmapFilter):Void
	{
		if (filters == null)
			filters = [];
		filters.push(filter);
		_filterMap.set(tag, filter);
	}

	public function removeFilter(tag:String):Void
	{
		var filter:BitmapFilter = _filterMap.get(tag);
		if (filter != null && filters != null)
			filters.remove(filter);
		_filterMap.remove(tag);
	}

	public function drawTriangles(graphic:FlxGraphic, vertices:DrawData<Float>, indices:DrawData<Int>, uvtData:DrawData<Float>, ?colors:DrawData<Int>,
			?position:FlxPoint, ?blend:BlendMode, repeat:Bool = false, smoothing:Bool = false, ?transform:ColorTransform, ?shader:FlxShader):Void
	{
		if (FlxG.renderBlit)
		{
			if (position == null)
				position = renderPoint.set();

			_bounds.set(0, 0, width, height);

			var verticesLength:Int = vertices.length;
			var currentVertexPosition:Int = 0;

			var tempX:Float, tempY:Float;
			var i:Int = 0;
			var bounds = renderRect.set();
			drawVertices.splice(0, drawVertices.length);

			while (i < verticesLength)
			{
				tempX = position.x + vertices[i];
				tempY = position.y + vertices[i + 1];

				drawVertices[currentVertexPosition++] = tempX;
				drawVertices[currentVertexPosition++] = tempY;

				if (i == 0)
				{
					bounds.set(tempX, tempY, 0, 0);
				}
				else
				{
					FlxDrawTrianglesItem.inflateBounds(bounds, tempX, tempY);
				}

				i += 2;
			}

			position.putWeak();

			if (!_bounds.overlaps(bounds))
			{
				drawVertices.splice(drawVertices.length - verticesLength, verticesLength);
			}
			else
			{
				trianglesSprite.graphics.clear();
				trianglesSprite.graphics.beginBitmapFill(graphic.bitmap, null, repeat, smoothing);
				trianglesSprite.graphics.drawTriangles(drawVertices, indices, uvtData);
				trianglesSprite.graphics.endFill();

				if (_useBlitMatrix)
					_helperMatrix.copyFrom(_blitMatrix);
				else
				{
					_helperMatrix.identity();
					_helperMatrix.translate(-viewMarginLeft, -viewMarginTop);
				}

				buffer.draw(trianglesSprite, _helperMatrix, transform);

				#if FLX_DEBUG
				if (FlxG.debugger.drawDebug)
				{
					var gfx:Graphics = FlxSpriteUtil.flashGfx;
					gfx.clear();
					gfx.lineStyle(1, FlxColor.BLUE, 0.5);
					gfx.drawTriangles(drawVertices, indices);
					buffer.draw(FlxSpriteUtil.flashGfxSprite, _helperMatrix);
				}
				#end
			}

			bounds.put();
		}
		else
		{
			_bounds.set(0, 0, width, height);
			final isColored = (colors != null && colors.length != 0) || (transform != null && transform.hasRGBMultipliers());
			final hasColorOffsets = (transform != null && transform.hasRGBAOffsets());

			final drawItem = startTrianglesBatch(graphic, smoothing, isColored, blend, hasColorOffsets, shader);
			drawItem.addTriangles(vertices, indices, uvtData, colors, position, _bounds, transform);
		}
	}

	function transformRect(rect:FlxRect):FlxRect
	{
		if (FlxG.renderBlit)
		{
			rect.offset(-viewMarginLeft, -viewMarginTop);

			if (_useBlitMatrix)
			{
				rect.x *= zoom;
				rect.y *= zoom;
				rect.width *= zoom;
				rect.height *= zoom;
			}
		}

		return rect;
	}

	function transformPoint(point:FlxPoint):FlxPoint
	{
		if (FlxG.renderBlit)
		{
			point.subtract(viewMarginLeft, viewMarginTop);

			if (_useBlitMatrix)
				point.scale(zoom);
		}

		return point;
	}

	inline function transformVector(vector:FlxPoint):FlxPoint
	{
		if (FlxG.renderBlit && _useBlitMatrix)
			vector.scale(zoom);

		return vector;
	}

	function transformObject(object:DisplayObject):DisplayObject
	{
		object.scaleX *= totalScaleX;
		object.scaleY *= totalScaleY;

		object.x -= scroll.x * totalScaleX;
		object.y -= scroll.y * totalScaleY;

		object.x -= 0.5 * width * (scaleX - initialZoom) * FlxG.scaleMode.scale.x;
		object.y -= 0.5 * height * (scaleY - initialZoom) * FlxG.scaleMode.scale.y;

		return object;
	}

	public function new(x = 0.0, y = 0.0, width = 0, height = 0, zoom = 0.0)
	{
		super();

		this.x = x;
		this.y = y;

		if (zoom == 0)
			zoom = defaultZoom;

		if (width <= 0)
			width = Math.ceil(FlxG.width / zoom);
		if (height <= 0)
			height = Math.ceil(FlxG.height / zoom);

		this.width = width;
		this.height = height;
		_flashRect = new Rectangle(0, 0, width, height);

		flashSprite.addChild(_scrollRect);
		_scrollRect.scrollRect = new Rectangle();

		pixelPerfectRender = FlxG.renderBlit;

		if (FlxG.renderBlit)
		{
			screen = new FlxSprite();
			buffer = new BitmapData(width, height, true, 0);
			screen.pixels = buffer;
			screen.origin.set();
			_flashBitmap = new Bitmap(buffer);
			_scrollRect.addChild(_flashBitmap);
			_fill = new BitmapData(width, height, true, FlxColor.TRANSPARENT);
		}
		else
		{
			canvas = new Sprite();
			_scrollRect.addChild(canvas);

			#if FLX_DEBUG
			debugLayer = new Sprite();
			_scrollRect.addChild(debugLayer);
			#end
		}

		set_color(FlxColor.WHITE);

		this.zoom = initialZoom = zoom;

		updateScrollRect();
		updateFlashOffset();
		updateFlashSpritePosition();
		updateInternalSpritePositions();

		bgColor = FlxG.cameras.bgColor;
	}

	override public function destroy():Void
	{
		FlxDestroyUtil.removeChild(flashSprite, _scrollRect);

		if (FlxG.renderBlit)
		{
			FlxDestroyUtil.removeChild(_scrollRect, _flashBitmap);
			screen = FlxDestroyUtil.destroy(screen);
			buffer = null;
			_flashBitmap = null;
			_fill = FlxDestroyUtil.dispose(_fill);
		}
		else
		{
			#if FLX_DEBUG
			FlxDestroyUtil.removeChild(_scrollRect, debugLayer);
			debugLayer = null;
			#end

			FlxDestroyUtil.removeChild(_scrollRect, canvas);
			if (canvas != null)
			{
				for (i in 0...canvas.numChildren)
				{
					canvas.removeChildAt(0);
				}
				canvas = null;
			}

			if (_headOfDrawStack != null)
			{
				clearDrawStack();
			}

			_blitMatrix = null;
			_helperMatrix = null;
			_helperPoint = null;
		}

		_bounds = FlxDestroyUtil.put(_bounds);
		scroll = FlxDestroyUtil.put(scroll);
		targetOffset = FlxDestroyUtil.put(targetOffset);
		deadzone = FlxDestroyUtil.put(deadzone);

		target = null;
		flashSprite = null;
		_scrollRect = null;
		_flashRect = null;
		_flashPoint = null;
		_fxFlashComplete = null;
		_fxFadeComplete = null;
		_fxShakeComplete = null;

		super.destroy();
	}

	override public function update(elapsed:Float):Void
	{
		if (target != null && followActive)
		{
			updateFollow();
			updateLerp(elapsed);
		}

		updateScroll();
		updateFlashSpritePosition();

		if (fxActive)
		{
			updateFlash(elapsed);
			updateFade(elapsed);
			updateShake(elapsed);
		}

		updateFlashSpritePosition();
	}

	public function updateScroll():Void
	{
		bindScrollPos(scroll);
	}

	public function bindScrollPos(scrollPos:FlxPoint)
	{
		final minX:Null<Float> = minScrollX == null ? null : minScrollX - viewMarginLeft;
		final maxX:Null<Float> = maxScrollX == null ? null : maxScrollX - viewMarginRight;
		final minY:Null<Float> = minScrollY == null ? null : minScrollY - viewMarginTop;
		final maxY:Null<Float> = maxScrollY == null ? null : maxScrollY - viewMarginBottom;

		scrollPos.x = FlxMath.bound(scrollPos.x, minX, maxX);
		scrollPos.y = FlxMath.bound(scrollPos.y, minY, maxY);
		return scrollPos;
	}

	function updateFollow():Void
	{
		if (deadzone == null)
		{
			target.getMidpoint(_point);
			_point.add(targetOffset);
			_scrollTarget.set(_point.x - width * 0.5, _point.y - height * 0.5);
		}
		else
		{
			var edge:Float;
			var targetX:Float = target.x + targetOffset.x;
			var targetY:Float = target.y + targetOffset.y;

			if (style == SCREEN_BY_SCREEN)
			{
				if (targetX >= viewRight)
				{
					_scrollTarget.x += viewWidth;
				}
				else if (targetX + target.width < viewLeft)
				{
					_scrollTarget.x -= viewWidth;
				}

				if (targetY >= viewBottom)
				{
					_scrollTarget.y += viewHeight;
				}
				else if (targetY + target.height < viewTop)
				{
					_scrollTarget.y -= viewHeight;
				}

				bindScrollPos(_scrollTarget);
			}
			else
			{
				edge = targetX - deadzone.x;
				if (_scrollTarget.x > edge)
				{
					_scrollTarget.x = edge;
				}
				edge = targetX + target.width - deadzone.x - deadzone.width;
				if (_scrollTarget.x < edge)
				{
					_scrollTarget.x = edge;
				}

				edge = targetY - deadzone.y;
				if (_scrollTarget.y > edge)
				{
					_scrollTarget.y = edge;
				}
				edge = targetY + target.height - deadzone.y - deadzone.height;
				if (_scrollTarget.y < edge)
				{
					_scrollTarget.y = edge;
				}
			}

			if ((target is FlxSprite))
			{
				if (_lastTargetPosition == null)
				{
					_lastTargetPosition = FlxPoint.get(target.x, target.y);
				}
				_scrollTarget.x += (target.x - _lastTargetPosition.x) * followLead.x;
				_scrollTarget.y += (target.y - _lastTargetPosition.y) * followLead.y;

				_lastTargetPosition.x = target.x;
				_lastTargetPosition.y = target.y;
			}
		}
	}

	function updateLerp(elapsed:Float)
	{
		if (followLerp >= 1.0)
		{
			scroll.copyFrom(_scrollTarget);
		}
		else if (followLerp > 0.0)
		{
			final adjustedLerp = 1.0 - Math.pow(1.0 - followLerp, elapsed * 60);

			scroll.x += (_scrollTarget.x - scroll.x) * adjustedLerp;
			scroll.y += (_scrollTarget.y - scroll.y) * adjustedLerp;
		}
	}

	function updateFlash(elapsed:Float):Void
	{
		if (_fxFlashAlpha > 0.0)
		{
			_fxFlashAlpha -= elapsed / _fxFlashDuration;
			if ((_fxFlashAlpha <= 0) && (_fxFlashComplete != null))
			{
				_fxFlashComplete();
			}
		}
	}

	function updateFade(elapsed:Float):Void
	{
		if (_fxFadeDuration == 0.0)
			return;

		if (_fxFadeIn)
		{
			_fxFadeAlpha -= elapsed / _fxFadeDuration;
			if (_fxFadeAlpha <= 0.0)
			{
				_fxFadeAlpha = 0.0;
				completeFade();
			}
		}
		else
		{
			_fxFadeAlpha += elapsed / _fxFadeDuration;
			if (_fxFadeAlpha >= 1.0)
			{
				_fxFadeAlpha = 1.0;
				completeFade();
			}
		}
	}

	function completeFade()
	{
		_fxFadeDuration = 0.0;
		if (_fxFadeComplete != null)
			_fxFadeComplete();
	}

	@:noCompletion function __get__rotated__matrix():FlxMatrix
	{
		__angleMatrix.identity();
		__angleMatrix.translate(-width * 0.5, -height * 0.5);
		if (shakeMatrixFix)
			__angleMatrix.translate(_fxShakeXOffset, _fxShakeYOffset);
		__angleMatrix.scale(scaleX, scaleY);
		if (!(_sinScrollAngle == 0 && _sinScrollAngle == 1))
			__angleMatrix.rotateWithTrig(_cosScrollAngle, _sinScrollAngle);
		__angleMatrix.translate(width * 0.5, height * 0.5);
		__angleMatrix.translate(x + baseX, y + baseY);
		__angleMatrix.scale(FlxG.scaleMode.scale.x, FlxG.scaleMode.scale.y);
		return __angleMatrix;
	}

	@:noCompletion function __get__bounds():FlxRect
	{
		__rotatedBounds.set(viewMarginLeft, viewMarginTop, viewWidth, viewHeight);
		return __get__rotated__bounds();
	}

	@:noCompletion extern inline function __get__rotated__bounds():FlxRect
	{
		return __rotatedBounds.getRotatedBounds(scrollAngle, FlxPoint.weak(__rotatedBounds.width * 0.5, __rotatedBounds.height * 0.5), __rotatedBounds);
	}

	@:noCompletion var _sinScrollAngle = 0.0;
	@:noCompletion var _cosScrollAngle = 1.0;
	@:noCompletion var _negativeSinScrollAngle = 0.0;
	@:noCompletion var _negativeCosScrollAngle = 1.0;

	@:noCompletion final __angleMatrix = new FlxMatrix();
	@:noCompletion final __rotatedBounds = new FlxRect();
	@:noCompletion final __origin = new FlxPoint();

	@:noCompletion inline function __update__trig()
	{
		final radians = mod(scrollAngle, 360) * flixel.math.FlxAngle.TO_RAD;
		_sinScrollAngle = Math.sin(radians);
		_cosScrollAngle = Math.cos(radians);
		_negativeSinScrollAngle = Math.sin(-radians);
		_negativeCosScrollAngle = Math.cos(-radians);
	}

	public static inline function mod(a:Float, b:Float):Float
	{
		b = Math.abs(b);
		return a - b * Math.floor(a / b);
	}

	function set_scrollAngle(NewAngle:Float):Float
	{
		if (scrollAngle != NewAngle)
		{
			scrollAngle = NewAngle;
			__update__trig();
		}
		return NewAngle;
	}

	var _fxShakeXOffset:Float = 0;
	var _fxShakeYOffset:Float = 0;

	function updateShake(elapsed:Float):Void
	{
		if (!shakeMatrixFix)
		{
			flashSprite.x -= _fxShakeXOffset;
			flashSprite.y -= _fxShakeYOffset;
		}

		_fxShakeXOffset = _fxShakeYOffset = 0;
		if (_fxShakeDuration > 0)
		{
			_fxShakeDuration -= elapsed;
			if (_fxShakeDuration <= 0)
			{
				if (_fxShakeComplete != null)
				{
					_fxShakeComplete();
				}
			}
			else
			{
				final pixelPerfect = pixelPerfectShake == null ? pixelPerfectRender : pixelPerfectShake;
				if (_fxShakeAxes.x)
				{
					_fxShakeXOffset = FlxG.random.float(-1, 1) * _fxShakeIntensity * width;
					if (pixelPerfect)
						_fxShakeXOffset = Math.fround(_fxShakeXOffset);
				}

				if (_fxShakeAxes.y)
				{
					_fxShakeYOffset = FlxG.random.float(-1, 1) * _fxShakeIntensity * height;
					if (pixelPerfect)
						_fxShakeYOffset = Math.fround(_fxShakeYOffset);
				}
			}

			if (shakeMatrixFix)
			{
				_fxShakeXOffset /= zoom;
				_fxShakeYOffset /= zoom;
			}
			else
			{
				_fxShakeXOffset *= FlxG.scaleMode.scale.x * zoom;
				_fxShakeYOffset *= FlxG.scaleMode.scale.y * zoom;
				flashSprite.x += _fxShakeXOffset;
				flashSprite.y += _fxShakeYOffset;
			}
		}
	}

	function updateFlashSpritePosition():Void
	{
		if (flashSprite != null)
		{
			flashSprite.x = (x + baseX) * FlxG.scaleMode.scale.x + _flashOffset.x;
			flashSprite.y = (y + baseY) * FlxG.scaleMode.scale.y + _flashOffset.y;
		}
	}

	function updateFlashOffset():Void
	{
		_flashOffset.x = width * 0.5 * FlxG.scaleMode.scale.x * initialZoom;
		_flashOffset.y = height * 0.5 * FlxG.scaleMode.scale.y * initialZoom;
	}

	function updateScrollRect():Void
	{
		var rect:Rectangle = (_scrollRect != null) ? _scrollRect.scrollRect : null;

		if (rect != null)
		{
			var extraX:Float = baseX * FlxG.scaleMode.scale.x;
			var extraY:Float = baseY * FlxG.scaleMode.scale.y;

			rect.x = rect.y = 0;

			rect.width = width * initialZoom * FlxG.scaleMode.scale.x + extraX * 2;
			rect.height = height * initialZoom * FlxG.scaleMode.scale.y + extraY * 2;

			_scrollRect.scrollRect = rect;

			_scrollRect.x = -0.5 * rect.width;
			_scrollRect.y = -0.5 * rect.height;
		}
	}

	function updateInternalSpritePositions():Void
	{
		if (FlxG.renderBlit)
		{
			if (_flashBitmap != null)
			{
				_flashBitmap.x = 0;
				_flashBitmap.y = 0;
			}
		}
		else
		{
			if (canvas != null)
			{
				canvas.x = -0.5 * width * (scaleX - initialZoom) * FlxG.scaleMode.scale.x + baseX * FlxG.scaleMode.scale.x;
				canvas.y = -0.5 * height * (scaleY - initialZoom) * FlxG.scaleMode.scale.y + baseY * FlxG.scaleMode.scale.y;

				canvas.scaleX = totalScaleX;
				canvas.scaleY = totalScaleY;

				#if FLX_DEBUG
				if (debugLayer != null)
				{
					debugLayer.x = canvas.x;
					debugLayer.y = canvas.y;

					debugLayer.scaleX = totalScaleX;
					debugLayer.scaleY = totalScaleY;
				}
				#end
			}
		}
	}

	public function follow(target:FlxObject, style = LOCKON, lerp = 1.0):Void
	{
		this.style = style;
		this.target = target;
		followLerp = lerp;
		_lastTargetPosition = FlxDestroyUtil.put(_lastTargetPosition);
		deadzone = FlxDestroyUtil.put(deadzone);

		switch (style)
		{
			case LOCKON:
				var w:Float = 0;
				var h:Float = 0;
				if (target != null)
				{
					w = target.width;
					h = target.height;
				}
				deadzone = FlxRect.get((width - w) / 2, (height - h) / 2 - h * 0.25, w, h);

			case PLATFORMER:
				final w:Float = (width / 8);
				final h:Float = (height / 3);
				deadzone = FlxRect.get((width - w) / 2, (height - h) / 2 - h * 0.25, w, h);

			case TOPDOWN:
				final helper = Math.max(width, height) / 4;
				deadzone = FlxRect.get((width - helper) / 2, (height - helper) / 2, helper, helper);

			case TOPDOWN_TIGHT:
				final helper = Math.max(width, height) / 8;
				deadzone = FlxRect.get((width - helper) / 2, (height - helper) / 2, helper, helper);

			case SCREEN_BY_SCREEN:
				deadzone = FlxRect.get(0, 0, width, height);

			case NO_DEAD_ZONE:
				deadzone = null;
		}
	}

	public function snapToTarget():Void
	{
		updateFollow();
		scroll.copyFrom(_scrollTarget);
	}

	public inline function focusOn(point:FlxPoint):Void
	{
		scroll.set(point.x - width * 0.5, point.y - height * 0.5);
		point.putWeak();
	}

	public function flash(Color:FlxColor = FlxColor.WHITE, Duration:Float = 1, ?OnComplete:Void->Void, Force:Bool = false):Void
	{
		if (!ClientPrefs.flashing)
			return;

		if (flashTarget != null)
		{
			flashTarget.flash(Color, Duration, OnComplete, Force);
			return;
		}

		if (!Force && (_fxFlashAlpha > 0.0))
			return;

		_fxFlashColor = Color;
		if (Duration <= 0)
			Duration = 0.000001;
		_fxFlashDuration = Duration;
		_fxFlashComplete = OnComplete;
		_fxFlashAlpha = 1.0;
	}

	public function fade(Color:FlxColor = FlxColor.BLACK, Duration:Float = 1, FadeIn:Bool = false, ?OnComplete:Void->Void, Force:Bool = false):Void
	{
		if (_fxFadeDuration > 0 && FadeIn == _fxFadeIn && !Force)
			return;

		_fxFadeColor = Color;
		if (Duration <= 0)
			Duration = 0.000001;

		_fxFadeIn = FadeIn;
		_fxFadeDuration = Duration;
		_fxFadeComplete = OnComplete;

		_fxFadeAlpha = _fxFadeIn ? 0.999999 : 0.000001;
	}

	public function shake(Intensity:Float = 0.05, Duration:Float = 0.5, ?OnComplete:Void->Void, Force:Bool = true, ?Axes:FlxAxes):Void
	{
		if (Axes == null)
			Axes = XY;

		if (!Force && _fxShakeDuration > 0)
			return;

		_fxShakeIntensity = Intensity;
		_fxShakeDuration = Duration;
		_fxShakeComplete = OnComplete;
		_fxShakeAxes = Axes;
	}

	public function stopFade():Void
	{
		_fxFadeAlpha = 0.0;
		_fxFadeDuration = 0.0;
	}

	public function stopFlash():Void
	{
		_fxFlashAlpha = 0.0;
		updateFlashSpritePosition();
	}

	public function stopShake():Void
	{
		_fxShakeDuration = 0.0;
	}

	public function stopFX():Void
	{
		_fxFadeAlpha = 0.0;
		_fxFadeDuration = 0.0;
		_fxFlashAlpha = 0.0;
		updateFlashSpritePosition();
		_fxShakeDuration = 0.0;
	}

	public function copyFrom(Camera:FlxCamera):FlxCamera
	{
		setScrollBounds(Camera.minScrollX, Camera.maxScrollX, Camera.minScrollY, Camera.maxScrollY);

		target = Camera.target;

		if (target != null)
		{
			if (Camera.deadzone == null)
			{
				deadzone = null;
			}
			else
			{
				if (deadzone == null)
				{
					deadzone = FlxRect.get();
				}
				deadzone.copyFrom(Camera.deadzone);
			}
		}
		return this;
	}

	public function fill(Color:FlxColor, BlendAlpha:Bool = true, FxAlpha:Float = 1.0, ?graphics:Graphics):Void
	{
		if (FlxG.renderBlit)
		{
			if (BlendAlpha)
			{
				_fill.fillRect(_flashRect, Color);
				buffer.copyPixels(_fill, _flashRect, _flashPoint, null, null, BlendAlpha);
			}
			else
			{
				buffer.fillRect(_flashRect, Color);
			}
		}
		else
		{
			if (FxAlpha == 0)
				return;

			final bounds = __get__bounds();
			final targetGraphics = (graphics == null) ? canvas.graphics : graphics;

			targetGraphics.overrideBlendMode(null);
			targetGraphics.beginFill(Color, FxAlpha);
			targetGraphics.drawRect(bounds.x, bounds.y, bounds.width, bounds.height);
			targetGraphics.endFill();
		}
	}

	@:allow(flixel.system.frontEnds.CameraFrontEnd)
	function drawFX():Void
	{
		if (_fxFlashAlpha > 0.0)
		{
			if (FlxG.renderBlit)
			{
				var color = _fxFlashColor;
				color.alphaFloat *= _fxFlashAlpha;
				fill(color);
			}
			else
			{
				final alpha = _fxFlashColor.alphaFloat * _fxFlashAlpha;
				fill(_fxFlashColor.rgb, true, alpha, canvas.graphics);
			}
		}

		if (_fxFadeAlpha > 0.0)
		{
			if (FlxG.renderBlit)
			{
				var color = _fxFadeColor;
				color.alphaFloat *= _fxFadeAlpha;
				fill(color);
			}
			else
			{
				final alpha = _fxFadeColor.alphaFloat * _fxFadeAlpha;
				fill(_fxFadeColor.rgb, true, alpha, canvas.graphics);
			}
		}
	}

	@:allow(flixel.system.frontEnds.CameraFrontEnd)
	function checkResize():Void
	{
		if (FlxG.renderBlit)
		{
			if (width != buffer.width || height != buffer.height)
			{
				var oldBuffer:FlxGraphic = screen.graphic;
				buffer = new BitmapData(width, height, true, 0);
				screen.pixels = buffer;
				screen.origin.set();
				_flashBitmap.bitmapData = buffer;
				_flashRect.width = width;
				_flashRect.height = height;
				_fill = FlxDestroyUtil.dispose(_fill);
				_fill = new BitmapData(width, height, true, FlxColor.TRANSPARENT);
				FlxG.bitmap.removeIfNoUse(oldBuffer);
			}

			updateBlitMatrix();
		}
	}

	inline function updateBlitMatrix():Void
	{
		_blitMatrix.identity();
		_blitMatrix.translate(-viewMarginLeft, -viewMarginTop);
		_blitMatrix.scale(scaleX, scaleY);

		_useBlitMatrix = (scaleX < initialZoom) || (scaleY < initialZoom);
	}

	public inline function setSize(Width:Int, Height:Int)
	{
		width = Width;
		height = Height;
	}

	public inline function setPosition(X:Float = 0, Y:Float = 0):Void
	{
		x = X;
		y = Y;
	}

	public function setScrollBoundsRect(X:Float = 0, Y:Float = 0, Width:Float = 0, Height:Float = 0, UpdateWorld:Bool = false):Void
	{
		if (UpdateWorld)
		{
			FlxG.worldBounds.set(X, Y, Width, Height);
		}

		setScrollBounds(X, X + Width, Y, Y + Height);
	}

	public function setScrollBounds(MinX:Null<Float>, MaxX:Null<Float>, MinY:Null<Float>, MaxY:Null<Float>):Void
	{
		minScrollX = MinX;
		maxScrollX = MaxX;
		minScrollY = MinY;
		maxScrollY = MaxY;
		updateScroll();
	}

	public function setScale(X:Float, Y:Float):Void
	{
		scaleX = X;
		scaleY = Y;

		totalScaleX = scaleX * FlxG.scaleMode.scale.x;
		totalScaleY = scaleY * FlxG.scaleMode.scale.y;

		if (FlxG.renderBlit)
		{
			updateBlitMatrix();

			if (_useBlitMatrix)
			{
				_flashBitmap.scaleX = initialZoom * FlxG.scaleMode.scale.x;
				_flashBitmap.scaleY = initialZoom * FlxG.scaleMode.scale.y;
			}
			else
			{
				_flashBitmap.scaleX = totalScaleX;
				_flashBitmap.scaleY = totalScaleY;
			}
		}

		calcMarginX();
		calcMarginY();

		updateScrollRect();
		updateInternalSpritePositions();
		updateFlashSpritePosition();

		FlxG.cameras.cameraResized.dispatch(this);
	}

	public function onResize():Void
	{
		updateFlashOffset();
		setScale(scaleX, scaleY);
	}

	public function getViewMarginRect(?rect:FlxRect)
	{
		if (rect == null)
			rect = FlxRect.get();

		return rect.set(viewMarginLeft, viewMarginTop, viewWidth, viewHeight);
	}

	public inline function containsPoint(point:FlxPoint, width:Float = 0, height:Float = 0):Bool
	{
		var extraX:Float = baseX / scaleX;
		var extraY:Float = baseY / scaleY;
		var contained = (point.x + width > viewMarginLeft - extraX) && (point.x < viewMarginRight + extraX)
			&& (point.y + height > viewMarginTop - extraY) && (point.y < viewMarginBottom + extraY);
		point.putWeak();
		return contained;
	}

	@:noCompletion inline function __containsPoint(point:FlxPoint, X:Float = 0, Y:Float = 0):Bool
		return FlxMath.pointInFlxRect(X, Y, __get__bounds());

	public inline function containsRect(rect:FlxRect):Bool
	{
		if (baseX == 0 && baseY == 0)
			return __get__bounds().overlaps(rect);
		var extraX:Float = baseX / scaleX;
		var extraY:Float = baseY / scaleY;
		__rotatedBounds.set(viewMarginLeft - extraX, viewMarginTop - extraY, viewWidth + extraX * 2, viewHeight + extraY * 2);
		return __get__rotated__bounds().overlaps(rect);
	}

	function set_width(Value:Int):Int
	{
		if (width != Value && Value > 0)
		{
			width = Value;
			calcMarginX();
			updateFlashOffset();
			updateScrollRect();
			updateInternalSpritePositions();

			FlxG.cameras.cameraResized.dispatch(this);
		}
		return Value;
	}

	function set_height(Value:Int):Int
	{
		if (height != Value && Value > 0)
		{
			height = Value;
			calcMarginY();
			updateFlashOffset();
			updateScrollRect();
			updateInternalSpritePositions();

			FlxG.cameras.cameraResized.dispatch(this);
		}
		return Value;
	}

	function set_zoom(Zoom:Float):Float
	{
		zoom = (Zoom == 0) ? defaultZoom : Zoom;
		setScale(zoom * fillZoom, zoom * fillZoom);
		return zoom;
	}

	function set_alpha(Alpha:Float):Float
	{
		alpha = FlxMath.bound(Alpha, 0, 1);
		if (FlxG.renderBlit)
		{
			_flashBitmap.alpha = Alpha;
		}
		else
		{
			canvas.alpha = Alpha;
		}
		return Alpha;
	}

	function set_angle(Angle:Float):Float
	{
		angle = Angle;
		_sinAngle = Math.sin(Angle * Math.PI / 180);
		_cosAngle = Math.cos(Angle * Math.PI / 180);
		return Angle;
	}

	function set_color(Color:FlxColor):FlxColor
	{
		color = Color;
		var colorTransform:ColorTransform;

		if (FlxG.renderBlit)
		{
			if (_flashBitmap == null)
			{
				return Color;
			}
			colorTransform = _flashBitmap.transform.colorTransform;
		}
		else
		{
			colorTransform = canvas.transform.colorTransform;
		}

		colorTransform.redMultiplier = color.redFloat;
		colorTransform.greenMultiplier = color.greenFloat;
		colorTransform.blueMultiplier = color.blueFloat;

		if (FlxG.renderBlit)
		{
			_flashBitmap.transform.colorTransform = colorTransform;
		}
		else
		{
			canvas.transform.colorTransform = colorTransform;
		}

		return Color;
	}

	function set_antialiasing(Antialiasing:Bool):Bool
	{
		antialiasing = Antialiasing;
		if (FlxG.renderBlit)
		{
			_flashBitmap.smoothing = Antialiasing;
		}
		return Antialiasing;
	}

	function set_x(x:Float):Float
	{
		this.x = x;
		updateFlashSpritePosition();
		return x;
	}

	function set_y(y:Float):Float
	{
		this.y = y;
		updateFlashSpritePosition();
		return y;
	}

	override function set_visible(visible:Bool):Bool
	{
		if (flashSprite != null)
		{
			flashSprite.visible = visible;
		}
		return this.visible = visible;
	}

	inline function calcMarginX():Void
	{
		viewMarginX = 0.5 * width * (scaleX - initialZoom) / scaleX;
	}

	inline function calcMarginY():Void
	{
		viewMarginY = 0.5 * height * (scaleY - initialZoom) / scaleY;
	}

	static inline function get_defaultCameras():Array<FlxCamera>
	{
		return _defaultCameras;
	}

	inline function get_viewMarginLeft():Float
	{
		return shakeMatrixFix ? viewMarginX - _fxShakeXOffset : viewMarginX;
	}

	inline function get_viewMarginTop():Float
	{
		return shakeMatrixFix ? viewMarginY - _fxShakeYOffset : viewMarginY;
	}

	inline function get_viewMarginRight():Float
	{
		return width - viewMarginX;
	}

	inline function get_viewMarginBottom():Float
	{
		return height - viewMarginY;
	}

	inline function get_viewWidth():Float
	{
		return width - viewMarginX * 2;
	}

	inline function get_viewHeight():Float
	{
		return height - viewMarginY * 2;
	}

	inline function get_viewX():Float
	{
		return scroll.x + viewMarginX;
	}

	inline function get_viewY():Float
	{
		return scroll.y + viewMarginY;
	}

	inline function get_viewLeft():Float
	{
		return viewX;
	}

	inline function get_viewTop():Float
	{
		return viewY;
	}

	inline function get_viewRight():Float
	{
		return scroll.x + viewMarginRight;
	}

	inline function get_viewBottom():Float
	{
		return scroll.y + viewMarginBottom;
	}

	@:deprecated("don't reference camera.camera")
	@:noCompletion
	override function get_camera():FlxCamera throw "don't reference camera.camera";

	@:deprecated("don't reference camera.camera")
	@:noCompletion
	override function set_camera(value:FlxCamera):FlxCamera throw "don't reference camera.camera";

	@:deprecated("don't reference camera.cameras")
	@:noCompletion
	override function get_cameras():Array<FlxCamera> throw "don't reference camera.cameras";

	@:deprecated("don't reference camera.cameras")
	@:noCompletion
	override function set_cameras(value:Array<FlxCamera>):Array<FlxCamera> throw "don't reference camera.cameras";

}

enum FlxCameraFollowStyle
{

	LOCKON;

	PLATFORMER;

	TOPDOWN;

	TOPDOWN_TIGHT;

	SCREEN_BY_SCREEN;

	NO_DEAD_ZONE;
}
