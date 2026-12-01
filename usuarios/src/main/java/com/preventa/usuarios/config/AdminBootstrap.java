package com.preventa.usuarios.config;

import com.preventa.usuarios.service.UsuarioService;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.context.annotation.*;

@Configuration
public class AdminBootstrap {
  @Bean
  CommandLineRunner admin(
      UsuarioService s,
      @Value("${eventpass.bootstrap.email}") String email,
      @Value("${eventpass.bootstrap.password}") String password) {
    return args -> {
      try {
        s.bootstrap(email, password);
      } catch (org.springframework.dao.DataIntegrityViolationException duplicate) {
        // Otra réplica puede haber creado la cuenta durante el primer INSERT.
        s.bootstrap(email, password);
      }
    };
  }
}
