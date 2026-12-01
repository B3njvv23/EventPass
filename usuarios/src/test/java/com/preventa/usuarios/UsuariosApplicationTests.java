package com.preventa.usuarios;

import static org.assertj.core.api.Assertions.*;

import com.preventa.usuarios.dto.UsuarioDto.*;
import com.preventa.usuarios.exception.ApiException;
import com.preventa.usuarios.service.UsuarioService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.test.context.ActiveProfiles;

@SpringBootTest
@ActiveProfiles("test")
class UsuariosApplicationTests {
  @Autowired UsuarioService usuarios;
  @Autowired JwtDecoder decoder;

  @Test
  void emiteJwtParaCompradorYRechazaUnaCuentaDesactivada() {
    var usuario =
        usuarios.registrar(new Registro("Ana", "ANA@example.invalid", "prueba-local-123"));
    var login = new Login("ana@example.invalid", "prueba-local-123");
    var jwt = decoder.decode(usuarios.login(login).accessToken());
    assertThat(jwt.getSubject()).isEqualTo(usuario.id().toString());
    assertThat(jwt.getClaimAsStringList("roles")).containsExactly("COMPRADOR");
    usuarios.eliminar(usuario.id());
    assertThatThrownBy(() -> usuarios.login(login)).isInstanceOf(ApiException.class);
  }
}
