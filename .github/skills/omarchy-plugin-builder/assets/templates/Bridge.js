.pragma library
// One shared JS instance per plugin folder: the service publishes itself here so
// its own widgets and panels still find it when bar.shell.serviceFor() returns
// null (a third-party replacement bar hands widgets a service-less facade).
var active = null

function publish(service) {
  active = service
}

function current() {
  return active
}

function clear(service) {
  if (active === service) active = null
}
