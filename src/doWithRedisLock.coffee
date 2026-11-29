_ = require "lodash"
crypto = require "crypto"
Promise = require "bluebird"
Redis = require "ioredis"
Redlock = require "redlock"
debug = require("debug") "do-with-redis-lock"
LockError = Redlock.LockError

clients = {}

hash = (value) -> crypto.createHash("sha256").update(value or "").digest "hex"

clientKey = ({ port, host, auth, db, connectionName }) ->
  JSON.stringify { port, host, auth: hash(auth), db: db or 1, connectionName }

createClient = ({ port, host, auth, db, connectionName }, key) ->
  client = Promise.promisifyAll new Redis { port, host, connectionName, family: 4, password: auth, db: db or 1 }
  client.once "end", -> delete clients[key] if clients[key] is client
  client

getRedis = (connection) ->
  return Promise.promisifyAll connection.redisClient if connection.redisClient
  key = clientKey connection
  clients[key] ?= createClient connection, key

redisIsConfigured = ({ port, host, auth, redisClient }) ->
  redisClient? or ( port? and host? and auth? )

connected = (redis, options) ->
  redlock =  new Redlock [ redis() ], _.merge({ retryCount: 0 }, options)
  execute: (command, key, expire) ->
    Promise.using redlock.disposer(key, expire), (lock) -> command()
    .catch LockError, ->
      debug "locked resource #{ key }"
      throw
        statusCode: options.lockedStatusCode or 503
        body:
          code: "concurrency_conflict"
          message: "Somebody is doing this at the same time at you"
    .finally -> redlock.quit() if options.disconnect
  

module.exports = (connection) -> 
  throw new Error "Missing connection credentials" unless connection? and redisIsConfigured(connection)
  redis = -> getRedis connection
  (command, key, expire = 120, options = {}) ->
    connected(redis, options).execute command, key, expire * 1000
