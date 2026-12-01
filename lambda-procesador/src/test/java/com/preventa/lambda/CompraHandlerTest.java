package com.preventa.lambda;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.amazonaws.services.lambda.runtime.ClientContext;
import com.amazonaws.services.lambda.runtime.CognitoIdentity;
import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.LambdaLogger;
import com.amazonaws.services.lambda.runtime.events.SQSBatchResponse;
import com.amazonaws.services.lambda.runtime.events.SQSEvent;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class CompraHandlerTest {
  private final ContextoPrueba context = new ContextoPrueba();
  private final List<String> peticiones = new CopyOnWriteArrayList<>();
  private HttpServer ordenes;
  private CompraHandler handler;

  @BeforeEach
  void iniciar() throws Exception {
    ordenes = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
    ordenes.createContext(
        "/internal/ordenes/",
        exchange -> {
          try (exchange) {
            String path = exchange.getRequestURI().getPath();
            peticiones.add(exchange.getRequestMethod() + " " + path);
            boolean autorizado =
                "prueba".equals(exchange.getRequestHeaders().getFirst("X-Internal-Key"));
            int estado = 403;
            if (autorizado) estado = path.contains("/2/") ? 503 : 200;
            exchange.sendResponseHeaders(estado, -1);
          }
        });
    ordenes.start();
    handler =
        new CompraHandler("http://127.0.0.1:" + ordenes.getAddress().getPort(), "prueba");
  }

  @AfterEach
  void detener() {
    if (ordenes != null) ordenes.stop(0);
  }

  @Test
  void reintentaSoloMensajesFallidosEnColaEstandar() {
    assertEquals(List.of("msg-2", "msg-error"), fallidos(false, "1", "2", "error", "3"));
    assertEquals(
        List.of(
            "POST /internal/ordenes/1/procesar",
            "POST /internal/ordenes/2/procesar",
            "POST /internal/ordenes/3/procesar"),
        peticiones);
    assertTrue(context.mensajes.contains("ordenProcesada=1 mensajeSqs=msg-1\n"));
  }

  @Test
  void noAdelantaMensajesTrasUnFalloFifo() {
    assertEquals(List.of("msg-2", "msg-3"), fallidos(true, "1", "2", "3"));
    assertEquals(2, peticiones.size());
  }

  @Test
  void devuelveMensajesPendientesSiLaInvocacionEstaPorExpirar() {
    context.tiempoRestanteMs = 900;
    assertEquals(List.of("msg-1", "msg-2"), fallidos(false, "1", "2"));
    assertTrue(peticiones.isEmpty());
  }

  private List<String> fallidos(boolean fifo, String... ids) {
    SQSEvent evento = new SQSEvent();
    evento.setRecords(
        Arrays.stream(ids)
            .map(
                id -> {
                  var mensaje = new SQSEvent.SQSMessage();
                  mensaje.setBody(id);
                  mensaje.setMessageId("msg-" + id);
                  mensaje.setEventSourceArn(
                      "arn:aws:sqs:us-east-1:123456789012:compras" + (fifo ? ".fifo" : ""));
                  return mensaje;
                })
            .toList());
    return handler.handleRequest(evento, context).getBatchItemFailures().stream()
        .map(SQSBatchResponse.BatchItemFailure::getItemIdentifier)
        .toList();
  }

  private static final class ContextoPrueba implements Context, LambdaLogger {
    private final List<String> mensajes = new ArrayList<>();
    private int tiempoRestanteMs = 30_000;

    @Override
    public String getAwsRequestId() {
      return "solicitud-sintetica";
    }

    @Override
    public String getLogGroupName() {
      return "/aws/lambda/prueba";
    }

    @Override
    public String getLogStreamName() {
      return "prueba";
    }

    @Override
    public String getFunctionName() {
      return "prueba";
    }

    @Override
    public String getFunctionVersion() {
      return "$LATEST";
    }

    @Override
    public String getInvokedFunctionArn() {
      return "arn:aws:lambda:us-east-1:123456789012:function:prueba";
    }

    @Override
    public CognitoIdentity getIdentity() {
      return null;
    }

    @Override
    public ClientContext getClientContext() {
      return null;
    }

    @Override
    public int getRemainingTimeInMillis() {
      return tiempoRestanteMs;
    }

    @Override
    public int getMemoryLimitInMB() {
      return 512;
    }

    @Override
    public LambdaLogger getLogger() {
      return this;
    }

    @Override
    public void log(String mensaje) {
      mensajes.add(mensaje);
    }

    @Override
    public void log(byte[] mensaje) {
      log(new String(mensaje, StandardCharsets.UTF_8));
    }
  }
}
