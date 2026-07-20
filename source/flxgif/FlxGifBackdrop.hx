package flxgif;

#if !flixel_addons
#error "Your project must use flixel-addons in order to use this class."
#end

import com.yagp.Gif;
import com.yagp.GifDecoder;
import com.yagp.GifRenderer.GifMap;
import com.yagp.GifPlayer;
import com.yagp.GifRenderer;

import flixel.FlxG;
import flixel.addons.display.FlxBackdrop;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.frames.FlxFramesCollection;
import flixel.graphics.frames.FlxFramesCollection.FlxFrameCollectionType;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.util.FlxAxes;
import flixel.util.FlxDestroyUtil;

import openfl.utils.AssetType;
import openfl.utils.Assets;
import openfl.utils.ByteArray;

import haxe.io.Bytes;

/**
 * `FlxGifBackdrop` displays scrolling GIF backgrounds using `FlxBackdrop`.
 *
 * It supports:
 * - live mode: animated BitmapData through `GifPlayer`
 * - map mode: spritesheet playback with original GIF delays
 */
class FlxGifBackdrop extends FlxBackdrop
{
	/**
	 * Live GIF player. Only used when `asMap == false`.
	 */
	public var player(default, null):GifPlayer;

	/**
	 * GIF spritemap. Only used when `asMap == true`.
	 */
	public var map(default, null):GifMap;

	/**
	 * Global speed multiplier for GIF playback.
	 */
	public var speed(default, set):Float = 1.0;

	/**
	 * Whether the backdrop should loop the GIF.
	 */
	public var loop:Bool = true;

	/**
	 * Called when one loop finishes.
	 */
	public var loopEndHandler:Void->Void;

	/**
	 * Called when a non-looping GIF reaches the end.
	 */
	public var animationEndHandler:Void->Void;

	private var _gif:Gif;
	private var _isMapMode:Bool = false;
	private var _mapFrame:Int = 0;
	private var _mapTime:Float = 0;
	private var _mapLoops:Int = 0;
	private var _mapMaxLoops:Int = 0;
	private var _mapGraphics:Array<FlxGraphic> = [];

	/**
	 * Creates a GIF backdrop.
	 *
	 * @param gif Optional GIF asset to load immediately.
	 * @param repeatAxes Axes on which to repeat.
	 * @param spacingX X spacing between repeated tiles.
	 * @param spacingY Y spacing between repeated tiles.
	 */
	#if (flixel_addons >= version("3.2.1"))
	public function new(?gif:FlxGifAsset, repeatAxes:FlxAxes = FlxAxes.XY, spacingX = 0.0, spacingY = 0.0):Void
	{
		super(repeatAxes, spacingX, spacingY);

		if (gif != null)
			loadGif(gif);
	}
	#else
	public function new(?gif:FlxGifAsset, repeatAxes:FlxAxes = FlxAxes.XY, spacingX = 0, spacingY = 0):Void
	{
		super(repeatAxes, spacingX, spacingY);

		if (gif != null)
			loadGif(gif);
	}
	#end

	/**
	 * Loads a GIF.
	 *
	 * @param gif GIF asset, path, Bytes, or ByteArray.
	 * @param asMap If true, loads the GIF as a spritesheet. If false, uses live BitmapData playback.
	 * @return This backdrop.
	 */
	public function loadGif(gif:FlxGifAsset, asMap:Bool = false):FlxGifBackdrop
	{
		clearGif();

		var bytes = getBytesFromGif(gif);

		if (bytes == null)
			return this;

		try
		{
			_gif = GifDecoder.parseByteArray(bytes);
		}
		catch (e:Dynamic)
		{
			FlxG.log.error('Failed to decode GIF: $e');
			return this;
		}

		if (_gif == null || _gif.frames == null || _gif.frames.length == 0)
		{
			FlxG.log.error("Decoded GIF has no frames.");
			return this;
		}

		_isMapMode = asMap;
		_mapMaxLoops = _gif.loops;

		if (asMap)
			loadAsMap(_gif);
		else
			loadAsPlayer(_gif);

		return this;
	}

	/**
	 * Loads decoded GIF through `GifPlayer`.
	 */
	private function loadAsPlayer(gif:Gif):Void
	{
		player = new GifPlayer(gif);
		player.speed = speed;
		player.loopEndHandler = loopEndHandler;
		player.animationEndHandler = animationEndHandler;

		loadGraphic(FlxGraphic.fromBitmapData(player.data, false, null, false));
		dirty = true;
	}

	/**
	 * Loads decoded GIF as a spritesheet.
	 */
	private function loadAsMap(gif:Gif):Void
	{
		final renderer = new GifRenderer(gif);
		renderer.cacheAllFrames();

		final delays:Array<Int> = [];
		
		if (_mapGraphics != null)
			for (g in _mapGraphics) g.destroy();

		_mapGraphics = [];

		for (i in 0...gif.frames.length)
		{
			final bmd = renderer.getCachedFrame(i);
			final frameBmd = bmd.clone(); 
			final graphic = FlxGraphic.fromBitmapData(frameBmd, false, null, false);

			graphic.destroyOnNoUse = false;

			_mapGraphics.push(graphic);
			delays.push(gif.frames[i].delay);
		}

		renderer.dispose();

		map = {
			data: null, 
			width: gif.width,
			height: gif.height,
			delays: delays
		};

		_mapFrame = 0;
		_mapTime = 0;
		_mapLoops = 0;

		if (_mapGraphics.length > 0)
			this.frames = _mapGraphics[0].imageFrame;

		dirty = true;
	}

	/**
	 * Reads bytes from supported GIF asset inputs.
	 */
	private function getBytesFromGif(gif:FlxGifAsset):ByteArray
	{
		final raw:Dynamic = gif;

		if (Std.isOfType(raw, Bytes))
			return ByteArray.fromBytes(cast raw);

		try
		{
			var byteArray:ByteArray = cast raw;

			if (byteArray != null)
				return byteArray;
		}
		catch (e:Dynamic) {}

		var path = Std.string(gif);
		var bytes:ByteArray = null;

		if (Assets.exists(path, AssetType.BINARY))
			bytes = Assets.getBytes(path);

		#if sys
		if (bytes == null && sys.FileSystem.exists(path))
			bytes = ByteArray.fromBytes(sys.io.File.getBytes(path));
		#end

		if (bytes == null)
			FlxG.log.error('Could not load GIF data from: $path');

		return bytes;
	}

	/**
	 * Updates GIF playback.
	 */
	override public function update(elapsed:Float):Void
	{
		if (player != null)
		{
			final oldFrame = player.frame;

			player.update(elapsed);

			if (oldFrame != player.frame)
			{
				dirty = true;
			}
		}
		else if (map != null && map.delays != null)
		{
			var advanced:Int = 0;
			var oldFrame:Int = _mapFrame;

			_mapTime += elapsed * 1000.0;

			while (_mapTime >= Math.max(10.0, map.delays[_mapFrame] / speed))
			{
				final delay = Math.max(10.0, map.delays[_mapFrame] / speed);
				_mapTime -= delay;
				
				_mapFrame++;

				if (_mapFrame >= map.delays.length)
				{
					if (loopEndHandler != null) 
						loopEndHandler();

					if (_mapMaxLoops != 0)
					{
						_mapLoops++;
						if (_mapLoops >= _mapMaxLoops)
						{
							_mapFrame = map.delays.length - 1;
							if (animationEndHandler != null) 
								animationEndHandler();
							break;
						}
					}
					_mapFrame = 0;
				}

				advanced++;
				if (advanced >= 4)
				{
					_mapTime = 0;
					break;
				}
			}

			if (oldFrame != _mapFrame && _mapGraphics.length > _mapFrame)
			{
				this.frames = _mapGraphics[_mapFrame].imageFrame;
				dirty = true;
			}

			if (animation != null && animation.frameIndex != _mapFrame)
			{
				animation.frameIndex = _mapFrame;
			}
		}

		super.update(elapsed);
	}

	/**
	 * Resets GIF playback.
	 */
	public function resetGif(play:Bool = true):Void
	{
		if (player != null)
		{
			player.reset(play);
			dirty = true;
			return;
		}

		if (map != null)
		{
			_mapFrame = 0;
			_mapTime = 0;
			_mapLoops = 0;

			if (_mapGraphics != null && _mapGraphics.length > 0)
				this.frames = _mapGraphics[0].imageFrame;

			dirty = true;
		}
	}

	/**
	 * Stops GIF playback.
	 */
	public function pauseGif():Void
	{
		if (player != null)
			player.playing = false;
	}

	/**
	 * Resumes GIF playback.
	 */
	public function resumeGif():Void
	{
		if (player != null)
			player.playing = true;
	}

	/**
	 * Clears currently loaded GIF resources.
	 */
	public function clearGif():Void
	{
		if (player != null)
		{
			player.dispose(true);
			player = null;
		}

		if (map != null)
		{
			map.data = FlxDestroyUtil.dispose(map.data);
			map = null;
		}

		if (_mapGraphics != null)
		{
			for (graphic in _mapGraphics)
				graphic.destroy();
			
			_mapGraphics = [];
		}

		this.frames = null;
		this.graphic = null;

		_gif = null;
		_isMapMode = false;
		_mapFrame = 0;
		_mapTime = 0;
		_mapLoops = 0;
		_mapMaxLoops = 0;
	}

	private function set_speed(value:Float):Float
	{
		speed = value <= 0 ? 0.0001 : value;

		if (player != null)
			player.speed = speed;

		return speed;
	}

	override public function destroy():Void
	{
		clearGif();

		loopEndHandler = null;
		animationEndHandler = null;

		super.destroy();
	}
}