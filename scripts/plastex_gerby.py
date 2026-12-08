#!/usr/bin/env python3

import runpy
import shutil
import sys
import base64
import html
import json
import re
from pathlib import Path

from plasTeX.Base.LaTeX.Verbatim import verbatim
from plasTeX.Context import ContextItem
from plasTeX.Packages import fancyvrb
from plasTeX.Renderers import Gerby


def render_map(jsonpath):
  """An interactive map beside a static PNG.

  <name>.map.json next to <name>.png holds
  pins, lines and polygons; the site shows a
  Leaflet map of OpenStreetMap in an iframe,
  the PDF keeps the PNG.
  """
  d = json.loads(
      jsonpath.read_text(encoding="utf-8")
  )
  page = (
      "<!DOCTYPE html><html><head>"
      "<meta charset=utf-8>"
      "<meta name=viewport content=\"width=device-width,initial-scale=1\">"
      "<link rel=stylesheet href=https://unpkg.com/leaflet@1.9.4/dist/leaflet.css>"
      "<script src=https://unpkg.com/leaflet@1.9.4/dist/leaflet.js></script>"
      "<style>html,body,#m{height:100%;margin:0}</style>"
      "</head><body><div id=m></div><script>"
      "var P=" + json.dumps(d.get("pins", [])) + ";"
      "var m=L.map(\"m\");"
      "L.tileLayer(\"https://tile.openstreetmap.org/{z}/{x}/{y}.png\","
      "{maxZoom:19,attribution:\"&copy; OpenStreetMap contributors\"}).addTo(m);"
      "var b=[];P.forEach(function(p,i){"
      "L.marker([p[0],p[1]]).addTo(m).bindPopup((i+1)+\" \"+p[2]);"
      "b.push([p[0],p[1]]);});"
      "var G=" + json.dumps(d.get("polygons", [])) + ";"
      "G.forEach(function(g){L.polygon(g.coords,"
      "{color:g.color,weight:2,fillOpacity:0.35}).addTo(m).bindPopup(g.name);});"
      "var Ln=" + json.dumps(d.get("lines", [])) + ";"
      "Ln.forEach(function(g){L.polyline(g.coords,"
      "{color:g.color,weight:4,opacity:0.7}).addTo(m).bindPopup(g.name);"
      "g.coords.forEach(function(c){b.push(c);});});"
      "var V=" + json.dumps(d.get("view")) + ";"
      "if(V){m.setView([V[0],V[1]],V[2]);}"
      "else{m.fitBounds(b,{padding:[30,30],maxZoom:12});}"
      "</script></body></html>"
  )
  return (
      '<iframe srcdoc="'
      + html.escape(page, quote=True) + '" '
      'style="width:100%;height:340px;'
      'border:1px solid #ccc" loading="lazy" '
      'title="'
      + html.escape(d.get("title", "Map"), quote=True)
      + '"></iframe>'
  )


def render_source_image(node):
  """Keep supplied PNGs visible in standalone tag HTML."""
  path = Path(node.imageoverride)
  if path.suffix.lower() != ".png":
    raise ValueError("Expected a PNG source figure")
  mapjson = path.with_suffix(".map.json")
  if mapjson.exists():
    return render_map(mapjson)
  data = base64.b64encode(path.read_bytes()).decode("ascii")
  options = node.attributes.get("options") or {}
  width = str(options.get("width", ""))
  match = re.fullmatch(
      r"\s*([0-9.]+)\s*\\(?:line|text)width\s*", width
  )
  percent = min(100, max(1, float(match[1]) * 100)) if match else 100
  return (
      '<img src="data:image/png;base64,' + data + '" '
      'alt="' + html.escape(path.stem, quote=True) + '" '
      'style="width:' + str(percent) + '%;max-width:100%;height:auto">'
  )


def is_source_image(path):
  """A PNG kept in a chapter's own folder <chapter>-assets."""
  folder = path.parent.name
  return path.suffix.lower() == ".png" and (
      folder.endswith("-assets")
      or folder == "nakajima-heisenberg"
  )


def install_source_images(renderer_class):
  original = renderer_class.loadTemplates

  def load_templates(self, document):
    original(self, document)
    fallback = self.get("includegraphics")

    def image(node):
      path = getattr(node, "imageoverride", None)
      if path and is_source_image(Path(path)):
        return render_source_image(node)
      return fallback(node) if fallback else ""

    self["includegraphics"] = image
    for name in TABULAR_NAMES:
      self[name] = render_tabular

  renderer_class.loadTemplates = load_templates


# Gerby's templates lack tabular, so each
# cell became its own paragraph on the site.
TABULAR_NAMES = ("tabular", "tabular*", "tabularx")
CELL_STYLE = (
    "padding:0.15em 0.6em;"
    "vertical-align:top;text-align:left;"
)


def render_tabular(node):
  try:
    return tabular_html(node)
  except Exception as error:
    print("tabular fallback:", error)
    return "".join(
        str(cell) for row in node for cell in row
    )


def tabular_html(node):
  rows = []
  for row in node:
    cells = []
    for cell in row:
      attributes = cell.attributes or {}
      spans = ""
      for key in ("rowspan", "colspan"):
        value = attributes.get(key)
        if value and int(value) > 1:
          spans += ' %s="%d"' % (key, int(value))
      style = CELL_STYLE + (cell.style.inline or "")
      content = str(cell).strip()
      single = re.fullmatch(
          r"<p>(.*)</p>", content, re.S
      )
      if single and "<p>" not in single[1]:
        content = single[1].strip()
      cells.append(
          '<td style="' + html.escape(style, quote=True)
          + '"' + spans + ">" + content + "</td>"
      )
    rows.append("<tr>" + "".join(cells) + "</tr>")
  return (
      '<table class="tabular" style="border-collapse:'
      'collapse;margin:0.5em auto">'
      + "".join(rows) + "</table>"
  )

try:
  import jinja2
except ImportError:
  jinja2 = None
else:
  if not hasattr(jinja2, "contextfunction"):
    jinja2.contextfunction = jinja2.pass_context


def context_item_getitem(context, key):
  seen = set()
  while context is not None:
    identifier = id(context)
    if identifier in seen:
      break
    seen.add(identifier)

    try:
      return dict.__getitem__(context, key)
    except KeyError:
      parent = context.parent
      if parent is context:
        break
      context = parent

  raise KeyError(key)


def parts_list(document):
  """Associate chapters with preceding parts."""
  parts = {}
  current = None
  stack = list(reversed(document.childNodes))

  while stack:
    node = stack.pop()
    if node.nodeName == "part":
      current = node.ref.source
      parts[current] = []
    elif (
      node.nodeName == "chapter"
      and current is not None
    ):
      parts[current].append(node.ref.source)
    stack.extend(reversed(node.childNodes))

  return parts


# fancyvrb calls strip() on these values.
FANCYVRB_TEXT_OPTIONS = (
  "frame",
  "framerule",
  "framesep",
  "fontfamily",
  "fontsize",
  "fontseries",
  "fontshape",
)


class FancyvrbVerbatim:
  """Name macro values such as \\footnotesize."""

  @staticmethod
  def parse(node, tex):
    result = verbatim.parse(node, tex)
    options = node.attributes.get("options")
    for key in FANCYVRB_TEXT_OPTIONS:
      value = (options or {}).get(key)
      if value is not None and not hasattr(
        value, "strip"
      ):
        options[key] = value.nodeName
    return result


def theorem_names(document):
  names = set(["thmenv"])
  try:
    path = "packages/amsthm/theorems"
    names.update(
        document.userdata.getPath(path) or [])
  except (KeyError, AttributeError):
    pass
  return names


def linear_representation(document):
  """Like Gerby.linearRepresentation, but amsthm
  environments (nodeName proposition, lemma, ...)
  count as statements, so proofs find them."""
  names = theorem_names(document)
  linear = []
  stack = list(document.childNodes)
  while stack:
    node = stack.pop()
    if node.nodeName in names or node.nodeName in [
        "proof", "reference", "history", "slogan"]:
      linear.append(node)
    stack.extend(node.childNodes)
  document.userdata["linear"] = list(
      reversed(linear))


def search_preceding_theorem(linear, node):
  names = theorem_names(node.ownerDocument)
  last = None
  for current in linear:
    if current.nodeName in names:
      last = current
    if current.isSameNode(node):
      return last.id if last is not None else None


def main():
  plastex = shutil.which("plastex")
  if plastex is None:
    raise SystemExit("plastex executable not found")

  ContextItem.__getitem__ = context_item_getitem
  Gerby.partsList = parts_list
  Gerby.linearRepresentation = linear_representation
  Gerby.searchPrecedingTheorem = (
      search_preceding_theorem)
  install_source_images(Gerby.Renderer)
  # fancyvrb.Verbatim.parse calls this name.
  fancyvrb.verbatim = FancyvrbVerbatim
  # plasTeX imports packages by short name.
  sys.modules["fancyvrb"] = fancyvrb
  sys.argv[0] = plastex
  runpy.run_path(plastex, run_name="__main__")


if __name__ == "__main__":
  main()
