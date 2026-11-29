_ = require "lodash"
Promise = require "bluebird"
Redis = require "ioredis"
should = require "should"

redisConn = {
  port: 6379
  host: "localhost"
  auth: ""
  connectionName: "anita"
}

KEY = "aKey"

describe "#doWithRedisLock", ->

  doWithRedisLock = require("./doWithRedisLock")(redisConn)
  doSomeWithLock = (options) -> doWithRedisLock _.constant(Promise.resolve().delay(500)), KEY, 120, options

  it "should execute a command", ->
    doSomeWithLock()

  it "should execute a command if previous operation is done", ->
    doSomeWithLock().then -> doSomeWithLock()

  it "should fail if the resource is locked", ->
    doConcurrently [doSomeWithLock(), doSomeWithLock()]
    .then ([ firstOperation, secondOperation ]) =>
      firstOperation.isFulfilled().should.be.true()
      secondOperation.isFulfilled().should.be.false()

  it "should retry if retrying is configured", ->
    doConcurrently [doSomeWithLock(), doSomeWithLock({ retryCount: 2, retryDelay: 500 })]
    .then (operations) ->
      operations.should.matchEach (operation) -> operation.isFulfilled().should.be.true()

  describe "connection reuse", ->

    sharedConn = _.assign {}, redisConn, { connectionName: "do-with-redis-lock-shared" }
    lockWith = (options) -> require("./doWithRedisLock")(sharedConn) _.constant(Promise.resolve()), "sharedKey", 120, options

    openConnections = ->
      admin = new Redis _.pick(redisConn, ["port", "host"])
      admin.client "list"
      .then (list) -> _.filter(list.split("\n"), (line) -> _.includes line, "name=#{ sharedConn.connectionName } ").length
      .finally -> admin.disconnect()

    it "should reuse the same redis connection across instances with the same configuration", ->
      Promise.each [1..5], -> lockWith()
      .then openConnections
      .then (count) -> count.should.eql 1

    it "should open a new connection after a disconnect", ->
      lockWith { disconnect: true }
      .delay 100
      .then -> lockWith()
      .then openConnections
      .then (count) -> count.should.eql 1

doConcurrently = (promises) ->
  Promise.all promises.map (it) -> it.reflect()
