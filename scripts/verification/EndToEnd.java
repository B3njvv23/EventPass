import java.io.IOException;
import java.net.*;
import java.net.http.*;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.*;
import java.util.stream.*;

/** Prueba HTTP reproducible sobre cuatro JAR reales y bases H2 aisladas, sin MySQL del alumno. */
public class EndToEnd {
  static final HttpClient HTTP = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(4)).build();
  static final List<Process> CHILDREN = new ArrayList<>();
  static final String KEY = UUID.randomUUID()+"-"+UUID.randomUUID();
  static final String PASSWORD = UUID.randomUUID().toString();
  static final int[] PORTS = {28081,28082,28083,28084};
  static final String[] SERVICES = {"usuarios","eventos","ordenes","tickets"};
  static final StringBuilder REPORT = new StringBuilder("# Verificacion HTTP de EventPass\n\nFecha UTC: "+Instant.now()+"\n\nCuatro JAR Java reales, cuatro bases H2 en memoria y procesamiento asincrono local.\n\n| Caso | Resultado |\n|---|---|\n");
  static int checks;
  static Path root, work;
  record Response(int status,String body) {}
  static String json(String value){return "\""+value.replace("\\","\\\\").replace("\"","\\\"")+"\"";}
  static String field(String value,String name){var m=Pattern.compile("\""+Pattern.quote(name)+"\"\\s*:\\s*\"([^\"]*)\"").matcher(value);if(!m.find())throw new IllegalStateException("Falta campo "+name);return m.group(1);}
  static long number(String value,String name){var m=Pattern.compile("\""+Pattern.quote(name)+"\"\\s*:\\s*(-?\\d+)").matcher(value);if(!m.find())throw new IllegalStateException("Falta campo "+name);return Long.parseLong(m.group(1));}
  static void ok(String name,boolean condition){if(!condition)throw new IllegalStateException(name);checks++;REPORT.append("| ").append(name).append(" | OK |\n");System.out.println("OK "+name);}
  static Response request(int svc,String method,String path,String token,String body) throws Exception {
    var b=HttpRequest.newBuilder(URI.create("http://127.0.0.1:"+PORTS[svc]+path)).timeout(Duration.ofSeconds(45));
    if(token!=null)b.header("Authorization","Bearer "+token);
    if(path.startsWith("/internal/"))b.header("X-Internal-Key",KEY);
    if(body!=null)b.header("Content-Type","application/json");
    b.method(method,body==null?HttpRequest.BodyPublishers.noBody():HttpRequest.BodyPublishers.ofString(body));
    var r=HTTP.send(b.build(),HttpResponse.BodyHandlers.ofString());return new Response(r.statusCode(),r.body());
  }
  static Response expect(String name,int code,int svc,String method,String path,String token,String body) throws Exception {var r=request(svc,method,path,token,body);if(r.status!=code)throw new IllegalStateException(name+": se esperaba HTTP "+code+" y se obtuvo HTTP "+r.status);ok(name+" (HTTP "+code+")",true);return r;}
  static String login(String email) throws Exception {var r=expect("Autenticacion "+email,200,0,"POST","/api/auth/login",null,"{\"email\":"+json(email)+",\"password\":"+json(PASSWORD)+"}");return field(r.body,"accessToken");}
  static Response confirmed(long id,String token) throws Exception {
    long end=System.nanoTime()+Duration.ofSeconds(45).toNanos();Response r;
    do{r=request(2,"GET","/api/ordenes/"+id,token,null);if(r.status==200&&field(r.body,"estado").equals("CONFIRMADA")){ok("Orden "+id+" confirmada por consumidor local asincrono",true);return r;}Thread.sleep(250);}while(System.nanoTime()<end);
    throw new IllegalStateException("La orden "+id+" no se confirmo automaticamente");
  }
  static String eventBody(String name,int capacity){return "{\"nombre\":"+json(name)+",\"lugar\":\"Recinto de pruebas aisladas\",\"fecha\":"+json(OffsetDateTime.now(ZoneOffset.UTC).plusMonths(4).toString())+",\"capacidad\":"+capacity+",\"precio\":1000}";}
  static void start(int i,Path h2) throws Exception {
    try(ServerSocket socket=new ServerSocket()){socket.bind(new InetSocketAddress("127.0.0.1",PORTS[i]));}
    Path jar=root.resolve(SERVICES[i]+"/target/"+SERVICES[i]+"-1.0.0.jar");
    if(!Files.exists(jar))throw new IllegalStateException("Falta "+jar+". Ejecutar mvnw verify en cada modulo.");
    String java=Path.of(System.getProperty("java.home"),"bin",System.getProperty("os.name").startsWith("Windows")?"java.exe":"java").toString();
    var args=new ArrayList<>(List.of(java,"-Xms32m","-Xmx192m","-XX:MaxMetaspaceSize=160m","-XX:ReservedCodeCacheSize=48m","-XX:ActiveProcessorCount=2","-XX:+UseSerialGC","-Dloader.path="+h2.toUri(),"-cp",jar.toString(),"org.springframework.boot.loader.launch.PropertiesLauncher","--server.address=127.0.0.1","--server.port="+PORTS[i],"--spring.config.import=","--spring.datasource.url=jdbc:h2:mem:e2e"+i+";MODE=MySQL;DB_CLOSE_DELAY=-1;LOCK_TIMEOUT=10000","--spring.datasource.driver-class-name=org.h2.Driver","--spring.datasource.username=sa","--spring.datasource.password=","--spring.jpa.database-platform=org.hibernate.dialect.H2Dialect","--spring.jpa.hibernate.ddl-auto=create-drop","--eventpass.jwt.secret="+KEY,"--eventpass.internal-key="+KEY,"--eventpass.bootstrap.email=staff@e2e.invalid","--eventpass.bootstrap.password="+PASSWORD,"--eventpass.eventos-url=http://127.0.0.1:"+PORTS[1],"--eventpass.tickets-url=http://127.0.0.1:"+PORTS[3],"--eventpass.queue.mode=local","--eventpass.queue.poll-ms=300"));
    var process=new ProcessBuilder(args).directory(work.toFile()).redirectErrorStream(true).redirectOutput(work.resolve(SERVICES[i]+".log").toFile()).start();CHILDREN.add(process);
    long end=System.nanoTime()+Duration.ofSeconds(240).toNanos();
    while(process.isAlive()&&System.nanoTime()<end){try{if(request(i,"GET","/actuator/health",null,null).status==200){System.out.println("LISTO "+SERVICES[i]);return;}}catch(IOException ignored){}Thread.sleep(500);}
    throw new IllegalStateException("No arranco "+SERVICES[i]+". Revisar target/verification/"+SERVICES[i]+".log");
  }
  static CompletableFuture<Response> concurrent(int svc,String path,String token,String body){return CompletableFuture.supplyAsync(()->{try{return request(svc,"POST",path,token,body);}catch(Exception ex){throw new CompletionException(ex);}});}
  public static void main(String[] args) throws Exception {
    root=Path.of(args.length>0?args[0]:".").toAbsolutePath().normalize();work=root.resolve("target/verification");Files.createDirectories(work);
    Path m2=Path.of(System.getProperty("user.home"),".m2/repository/com/h2database/h2");
    Path h2;try(var files=Files.walk(m2)){h2=files.filter(f->f.getFileName().toString().matches("h2-[0-9].*\\.jar")).max(Comparator.comparing(Path::toString)).orElseThrow(()->new IllegalStateException("Ejecutar mvnw verify para descargar H2 primero"));}
    try {
      for(int i:new int[]{0,1,3,2})start(i,h2);
      String staff=login("staff@e2e.invalid");
      expect("Registro comprador",201,0,"POST","/api/auth/registro",null,"{\"nombre\":\"Comprador E2E\",\"email\":\"buyer@e2e.invalid\",\"password\":"+json(PASSWORD)+"}");
      String buyer=login("buyer@e2e.invalid");
      expect("JWT requerido",401,1,"GET","/api/eventos",null,null);
      expect("Comprador no administra usuarios",403,0,"GET","/api/usuarios",buyer,null);
      expect("Comprador no crea eventos",403,1,"POST","/api/eventos",buyer,eventBody("Privado",3));
      expect("Datos invalidos",400,1,"POST","/api/eventos",staff,"{\"nombre\":\"\",\"capacidad\":0}");
      var crudEvent = expect("CRUD: crear un evento sin reservas", 201, 1, "POST", "/api/eventos", staff, eventBody("Evento CRUD", 2));
      String crudPath = "/api/eventos/" + number(crudEvent.body, "id");
      var crudRead = expect("CRUD: leer evento creado", 200, 1, "GET", crudPath, buyer, null);
      ok("CRUD: la lectura conserva el nombre", field(crudRead.body, "nombre").equals("Evento CRUD"));
      expect("CRUD: actualizar el evento", 200, 1, "PUT", crudPath, staff, eventBody("Evento CRUD editado", 4));
      var crudReloaded = expect("CRUD: leer evento actualizado", 200, 1, "GET", crudPath, buyer, null);
      ok("CRUD: el nombre y el aforo actualizado se persisten",
          field(crudReloaded.body, "nombre").equals("Evento CRUD editado") && number(crudReloaded.body, "capacidad") == 4);
      expect("CRUD: eliminar evento sin reservas", 204, 1, "DELETE", crudPath, staff, null);
      expect("CRUD: consultar el evento eliminado", 404, 1, "GET", crudPath, buyer, null);
      var event=expect("Crear evento",201,1,"POST","/api/eventos",staff,eventBody("Compra E2E",3));long eventId=number(event.body,"id");
      expect("Actualizar evento",200,1,"PUT","/api/eventos/"+eventId,staff,eventBody("Compra E2E actualizada",3));
      var orderBody="{\"eventoId\":"+eventId+",\"cantidad\":2,\"claveSolicitud\":\"e2e-principal\"}";
      var order=expect("Crear orden",201,2,"POST","/api/ordenes",buyer,orderBody);long orderId=number(order.body,"id");
      var repeat=expect("Reintento idempotente",201,2,"POST","/api/ordenes",buyer,orderBody);ok("Reintento conserva ID",number(repeat.body,"id")==orderId);
      expect("Clave incompatible",409,2,"POST","/api/ordenes",buyer,orderBody.replace("\"cantidad\":2","\"cantidad\":1"));
      var processed=confirmed(orderId,buyer);ok("Total de dos entradas",number(processed.body,"total")==2000);
      var aforo=expect("Disponibilidad tras compra",200,1,"GET","/api/eventos/"+eventId+"/disponibilidad",buyer,null);ok("Reserva de dos cupos",number(aforo.body,"disponibles")==1);
      var tickets=expect("Consultar tickets del comprador",200,3,"GET","/api/tickets?page=0&size=100&sort=id,asc",buyer,null);ok("Dos tickets sin duplicados",number(tickets.body,"totalElements")==2);
      long ticketId=number(tickets.body,"id");String code=field(tickets.body,"codigo");String validation="{\"codigo\":"+json(code)+",\"eventoId\":"+eventId+"}";
      expect("Editar titular",200,3,"PUT","/api/tickets/"+ticketId,buyer,"{\"titular\":\"Titular E2E\"}");
      expect("Comprador no valida ingresos",403,3,"POST","/api/tickets/validaciones",buyer,validation);
      expect("Ticket de otro evento",409,3,"POST","/api/tickets/validaciones",staff,validation.replace("\"eventoId\":"+eventId,"\"eventoId\":99999"));
      var first=concurrent(3,"/api/tickets/validaciones",staff,validation);var second=concurrent(3,"/api/tickets/validaciones",staff,validation);
      List<Integer> statuses=Stream.of(first.join().status,second.join().status).sorted().toList();ok("Ingreso concurrente: exactamente un 200 y un 409",statuses.equals(List.of(200,409)));
      expect("Orden con ingreso no se cancela",409,2,"DELETE","/api/ordenes/"+orderId,buyer,null);
      var cancelable=expect("Segunda orden cancelable",201,2,"POST","/api/ordenes",buyer,"{\"eventoId\":"+eventId+",\"cantidad\":1,\"claveSolicitud\":\"e2e-cancelable\"}");long cancelId=number(cancelable.body,"id");confirmed(cancelId,buyer);
      expect("Cancelar orden sin uso",204,2,"DELETE","/api/ordenes/"+cancelId,buyer,null);
      ok("Cancelacion libera aforo",number(request(1,"GET","/api/eventos/"+eventId+"/disponibilidad",buyer,null).body,"disponibles")==1);
      var race=expect("Evento para concurrencia de aforo",201,1,"POST","/api/eventos",staff,eventBody("Un solo cupo",1));long raceId=number(race.body,"id");
      String reservation="/internal/eventos/"+raceId+"/reservas";var a=concurrent(1,reservation,null,"{\"ordenId\":90001,\"cantidad\":1}");var z=concurrent(1,reservation,null,"{\"ordenId\":90002,\"cantidad\":1}");
      ok("Reserva concurrente evita sobreventa",Stream.of(a.join().status,z.join().status).sorted().toList().equals(List.of(200,409)));
      expect("Evento inexistente",404,1,"GET","/api/eventos/99999",buyer,null);
      REPORT.append("\nTotal: **").append(checks).append(" comprobaciones correctas**.\n");Files.writeString(work.resolve("RESULTADO.md"),REPORT);System.out.println("E2E COMPLETO: "+checks+" comprobaciones. Informe: "+work.resolve("RESULTADO.md"));
    } catch(Exception ex){REPORT.append("\nFALLO: ").append(ex.getClass().getSimpleName()).append(": ").append(ex.getMessage()).append("\n");Files.writeString(work.resolve("RESULTADO.md"),REPORT);throw ex;
    } finally {for(var child:CHILDREN){child.destroy();if(!child.waitFor(12,TimeUnit.SECONDS)){child.destroyForcibly();child.waitFor();}}}
  }
}
