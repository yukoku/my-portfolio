FROM node:24-slim AS node

# slim ではない ruby イメージには、gem のビルドに必要なもの（gcc, make, libpq-dev など）と
# git, curl, imagemagick が入っている。apt のダウンロードは回線によって非常に遅いため使わない
FROM ruby:3.4.13
ENV LANG C.UTF-8

# アセットのコンパイル (ExecJS) に使う Node.js。npm は使わないので本体だけをコピーする
COPY --from=node /usr/local/bin/node /usr/local/bin/node

RUN gem install bundler -v 2.6.9

WORKDIR /tmp
ADD Gemfile Gemfile
ADD Gemfile.lock Gemfile.lock
# sassc など C/C++ のコンパイルが時間の大半を占めるため、make を並列にする。
# ダウンロードした gem は BuildKit のキャッシュに残し、Gemfile を変えたときに再利用する
RUN --mount=type=cache,target=/usr/local/bundle/cache \
    MAKEFLAGS=-j4 bundle install

ENV APP_HOME /myapp
RUN mkdir -p $APP_HOME
WORKDIR $APP_HOME
ADD . $APP_HOME
