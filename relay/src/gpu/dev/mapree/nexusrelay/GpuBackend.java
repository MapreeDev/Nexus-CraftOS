package dev.mapree.nexusrelay;

import java.util.List;
import java.util.Map;

/** O que o processo da placa sabe fazer: executar um lote de comandos e ler o canvas. */
interface GpuBackend {
    record Frame(int width, int height, byte[] rgb) {}

    String name();

    /** devolve os erros (como o uncapturederror do WebGPU); reads recebe o que foi lido. Lanca se a placa morreu. */
    List<String> run(List<?> commands, Map<Integer, byte[]> reads);

    /** o canvas em RGB; null: nao existe */
    Frame frame(int canvas);
}
