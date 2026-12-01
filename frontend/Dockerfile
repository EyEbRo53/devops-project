# Stage 1: collect only the static files the site needs
FROM alpine:3.24.4 AS build
WORKDIR /site
COPY index.html style.css script.js ./

# Stage 2: Nginx from the Alpine package repository, which gets security fixes quickly
FROM alpine:3.24.4
RUN apk add --no-cache nginx=1.30.8-r1 libcrypto3=3.5.10-r0 libssl3=3.5.10-r0
COPY nginx.conf /etc/nginx/nginx.conf
COPY --from=build /site /usr/share/nginx/html

# The nginx user is created by the Alpine nginx package.
USER nginx
EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"]
