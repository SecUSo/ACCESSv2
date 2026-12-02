FROM php:8.1-apache

RUN docker-php-ext-install mysqli pdo pdo_mysql && docker-php-ext-enable pdo_mysql

# The code uses short open tags (<?) throughout. Errors go to the container log, not into pages.
RUN { \
      echo 'short_open_tag = On'; \
      echo 'display_errors = Off'; \
      echo 'log_errors = On'; \
      echo 'error_log = /dev/stderr'; \
    } > "$PHP_INI_DIR/conf.d/accessv2.ini"
