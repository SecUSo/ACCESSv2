FROM php:8.6-apache

RUN docker-php-ext-install mysqli pdo pdo_mysql && docker-php-ext-enable pdo_mysql

# The code uses short open tags (<?) throughout. Errors go to the container log, not into pages.
RUN { \
      echo 'short_open_tag = On'; \
      echo 'display_errors = Off'; \
      echo 'log_errors = On'; \
      echo 'error_log = /dev/stderr'; \
    } > "$PHP_INI_DIR/conf.d/accessv2.ini"

# Only the front controller and static assets are reachable. Templates (content/), classes,
# the bundled bibtexbrowser and all other files cannot be requested directly.
RUN { \
      echo '<LocationMatch "^/(?!(index\.php)?$|(css|js|img|fonts)/)">'; \
      echo '    Require all denied'; \
      echo '</LocationMatch>'; \
    } > /etc/apache2/conf-available/accessv2-readonly.conf \
 && a2enconf accessv2-readonly
