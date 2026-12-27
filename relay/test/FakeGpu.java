package dev.mapree.nexusrelay;

import java.io.IOException;
import java.util.*;

/** Um nexus-gpu.jar sem placa: o mesmo GpuHost, com uma "placa" de mentira. */
final class FakeGpu implements GpuBackend {
    private final Map<Integer, byte[]> buffers = new HashMap<>();

    public static void main(String[] args) throws IOException {
        var out = System.out;
        System.setOut(System.err);
        new GpuHost(new FakeGpu()).pipe(System.in, out);
    }

    @Override
    public String name() {
        return "placa de mentira";
    }

    @Override
    public List<String> run(List<?> commands, Map<Integer, byte[]> reads) {
        var errors = new ArrayList<String>();
        for (var one : commands) {
            var c = (List<?>) one;
            switch ((String) c.get(0)) {
                case "hang" -> {
                    try {
                        Thread.sleep(60_000);
                    } catch (InterruptedException e) {
                        throw new IllegalStateException(e);
                    }
                }
                case "crash" -> System.exit(3);
                case "lost" -> throw new IllegalStateException("a placa perdeu o dispositivo");
                case "bad" -> errors.add("comando ruim");
                // como a placa: "buffer" guarda o conteudo e "read" (buffer, inicio, tamanho, leitura) devolve
                case "buffer" -> buffers.put(((Number) c.get(1)).intValue(), c.size() > 3 ? (byte[]) c.get(3) : new byte[0]);
                case "read" -> {
                    int from = ((Number) c.get(2)).intValue();
                    var data = buffers.getOrDefault(((Wire.Ref) c.get(1)).id(), new byte[0]);
                    reads.put(((Number) c.get(4)).intValue(), Arrays.copyOfRange(data, from, from + ((Number) c.get(3)).intValue()));
                }
                default -> {
                }
            }
        }
        return errors;
    }

    /** canvas 1: metade esquerda vermelha, direita azul */
    @Override
    public Frame frame(int canvas) {
        if (canvas != 1) return null;
        int w = 64, h = 48;
        var rgb = new byte[w * h * 3];
        for (int i = 0; i < w * h; i++) rgb[i * 3 + (i % w < w / 2 ? 0 : 2)] = (byte) 200;
        return new Frame(w, h, rgb);
    }
}
