package com.preventa.lambda;

import com.amazonaws.services.lambda.runtime.*;
import com.amazonaws.services.lambda.runtime.events.*;
import java.io.IOException;
import java.net.URI;
import java.net.http.*;
import java.time.Duration;
import java.util.*;

/** Procesa entregas SQS con respuesta parcial ReportBatchItemFailures. */
public class CompraHandler implements RequestHandler<SQSEvent, SQSBatchResponse> {
  private final HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
  private final String url;
  private final String clave;

  public CompraHandler() {
    this(env("ORDENES_URL"), env("INTERNAL_KEY"));
  }

  CompraHandler(String url, String clave) {
    this.url = url.replaceAll("/+$", "");
    this.clave = clave;
  }

  private static String env(String name) {
    String value = System.getenv(name);
    if (value == null || value.isBlank()) throw new IllegalStateException(name + " requerido");
    return value;
  }

  @Override
  public SQSBatchResponse handleRequest(SQSEvent event, Context context) {
    List<SQSBatchResponse.BatchItemFailure> failures = new ArrayList<>();
    boolean detener = false;
    for (SQSEvent.SQSMessage message : event.getRecords()) {
      // Entregar la respuesta parcial antes de que Lambda termine la invocación por timeout.
      int disponible = context.getRemainingTimeInMillis() - 1500;
      if (detener || disponible <= 0) {
        failures.add(new SQSBatchResponse.BatchItemFailure(message.getMessageId()));
        detener = true;
        continue;
      }
      try {
        long id = Long.parseLong(message.getBody().trim());
        if (id <= 0) throw new IllegalArgumentException("ID inválido");
        HttpRequest request = HttpRequest.newBuilder(URI.create(url + "/internal/ordenes/" + id + "/procesar"))
            .timeout(Duration.ofMillis(Math.min(25_000, disponible)))
            .header("X-Internal-Key", clave)
            .POST(HttpRequest.BodyPublishers.noBody()).build();
        var response = client.send(request, HttpResponse.BodyHandlers.discarding());
        if (response.statusCode() < 200 || response.statusCode() >= 300)
          throw new IOException("HTTP " + response.statusCode());
        context.getLogger().log("ordenProcesada=" + id + " mensajeSqs=" + message.getMessageId() + "\n");
      } catch (Exception ex) {
        if (ex instanceof InterruptedException) {
          Thread.currentThread().interrupt();
          detener = true;
        }
        context.getLogger().log("mensajeFallido=" + message.getMessageId()
            + " causa=" + ex.getClass().getSimpleName() + "\n");
        failures.add(new SQSBatchResponse.BatchItemFailure(message.getMessageId()));
        if (message.getEventSourceArn() != null && message.getEventSourceArn().endsWith(".fifo"))
          detener = true;
      }
    }
    return new SQSBatchResponse(failures);
  }
}
