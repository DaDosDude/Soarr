import QtQuick 2.0
Item { id: ps; property bool _noGrabbing: false; property bool dragInProgress: false; property bool busy: false; property int grabs: 0; function _grabMouse() { grabs++ } property var pages: []; property var currentPage: pages.length ? pages[pages.length-1] : null; property int depth: pages.length
  function push(p, props, op) { var c = (typeof p === "string" || p.toString().indexOf("qrc")===0 || p.toString().indexOf("file")===0) ? Qt.createComponent(p) : p;
    if (c.status === Component.Error) { console.warn("COMPONENT ERROR " + c.errorString()); return null }
    var o = c.createObject(ps, props || {}); if (o) { o.width = ps.width; o.height = ps.height; o.z = pages.length } if (!o) { console.warn("CREATE FAILED " + p); return null }
    var a = pages.slice(); a.push(o); pages = a; return o }
  function replace(p, props, op) { popOne(); return push(p, props, op) }
  function popOne() { var a = pages.slice(); var o = a.pop(); pages = a; if (o) { var at = o._attachedPage; o.visible = false; o.enabled = false; o.destroy(); if (at && pages.indexOf(at) < 0) at.destroy() } }
  // Attached page (Silica): created now, entered by swiping forward (navigateForward)
  function pushAttached(p, props) { var c = Qt.createComponent(p); if (c.status === Component.Error) { console.warn("COMPONENT ERROR " + c.errorString()); return null }
    var o = c.createObject(ps, props || {}); o.width = ps.width; o.height = ps.height; o.visible = false; var cur = currentPage; cur._attachedPage = o; cur.canNavigateForward = true; return o }
  function popAttached() { var cur = currentPage; if (!cur || !cur._attachedPage) return; var at = cur._attachedPage; cur._attachedPage = null; cur.canNavigateForward = false; if (pages.indexOf(at) < 0) at.destroy() }
  function navigateForward() { var at = currentPage && currentPage._attachedPage; if (!at) return null; at.visible = true; at.z = pages.length; var a = pages.slice(); a.push(at); pages = a; return at }
  function nextPage(pg) { return (pg || currentPage)._attachedPage || null }
  // pop() pops the top page; pop(page) pops everything above page (Silica)
  function pop(page, op) { if (page && pages.indexOf(page) >= 0) { while (pages.length && pages[pages.length - 1] !== page) popOne() } else popOne() }
  function previousPage(pg) { var i = pg ? pages.indexOf(pg) : pages.length - 1; return i > 0 ? pages[i - 1] : null }
  function clear() { while (pages.length) popOne() } }
