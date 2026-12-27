package dev.mapree.nexusrelay;

import java.util.List;
import java.util.Map;

/** What the board process can do: run a batch of commands and read the canvas. */
interface GpuBackend {
    record Frame(int width, int height, byte[] rgb) {}

    String name();

    /** returns the errors (like the WebGPU uncapturederror); reads receives what was read. Throws if the board died. */
    List<String> run(List<?> commands, Map<Integer, byte[]> reads);

    /** the canvas in RGB; null: it does not exist */
    Frame frame(int canvas);
}
