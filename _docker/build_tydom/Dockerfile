FROM node:26.15.0-bookworm-slim@sha256:4a5807762790d6e489c993634938788d597859e636be4c5219f4f3690119ba2f
LABEL vzwingma.domatic.tydom.image.authors="vincent.zwingmann@github.com"

ENV NODE_ENV=production

# La box Tydom impose la renégociation TLS legacy et un certificat à clé faible (< 1024 bits),
# refusés par défaut par OpenSSL 3 (Node 26).
# Périmètre limité à ce conteneur.
RUN mkdir -p /usr/local/etc && printf '%s\n' 'nodejs_conf = openssl_init' '' '[openssl_init]' 'ssl_conf = ssl_sect' '' '[ssl_sect]' 'system_default = system_default_sect' '' '[system_default_sect]' 'Options = UnsafeLegacyRenegotiation' 'CipherString = DEFAULT:@SECLEVEL=0' > /usr/local/etc/tydom-openssl.cnf
ENV OPENSSL_CONF=/usr/local/etc/tydom-openssl.cnf

WORKDIR /usr/app

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY app.js ./

EXPOSE 9001

CMD ["node" , "app.js"]
