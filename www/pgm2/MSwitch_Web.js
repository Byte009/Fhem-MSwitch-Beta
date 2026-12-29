/**
 * MSwitch_Web.js
 * JavaScript-Zusatzdatei für die MSwitch-Detailansicht in FHEMWEB.
 * Autor: Byte09
 *
 * Abhängigkeiten: MSwitch-Perl-Modul, FHEMWEB und jQuery.
 * Sprachtexte werden zentral vom Perl-Modul bereitgestellt.
 * Bestehende Funktionsnamen, Schnittstellen und Befehlsformate bleiben
 * aus Gründen der Kompatibilität unverändert.
 */

// >>> MSW_UI_I18N BEGIN: Sprachschnittstelle zum MSwitch-Perl-Modul.
// Das Perl-Modul lädt die externen Sprachdateien und stellt die Texte für
// JavaScript bereit. Fehlende Schlüssel bleiben sichtbar.
function MSwitch_UI_Text(key) {
    var table = window.MSwitch_UI_Texts;
    return table && Object.prototype.hasOwnProperty.call(table, key) ? table[key] : "[" + key + "]";
}

function MSwitch_UI_TextAttr(key) {
    return MSwitch_UI_Text(key)
        .replace(/&/g, "&amp;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;");
}
// <<< MSW_UI_I18N END

// -----------------------------------------------------------------------------
// Vom Perl-Modul bereitgestellte Variablen (historische Referenz):
// -----------------------------------------------------------------------------

var version = '8.0.20';
var info = '';
var debug = 'off';
var datatarget = 'undef';

//var innerset = $( "div[cmd='set']" ).html();
// -----------------------------------------------------------------------------
var checkfield = '';
// Ursprünglichen HTML-Code für nicht verfügbare Einträge sichern (historische Referenz).
// var ORGdistricode = $( "#Distributor" ).html();

var globaldetails2 = 'start';
var globallock = '';
var t = $("#MSwitchWebTR"), ip = $(t).attr("ip"), ts = $(t).attr("ts");
FW_replaceWidget("[name=aw_ts]", "aw_ts", ["time"], "12:00");
$("[name=aw_ts] input[type=text]").attr("id", "aw_ts");

var randomdev = [];
var target = document.querySelector('div[informid="' + devicename + '-Debug"]'); // Debug-Log
var config = { attributes: true, childList: true, characterData: true }; // Debug-Log

$(function () {
    $("<p style='text-align: left;' name='sethelp'>" + MSwitch_UI_Text("js_help") + "</p>").appendTo("div[cmd='get']");
    $("[name=sethelp]").css("display", "none");

    $("<p style='text-align: left;' name='attrhelp'>" + MSwitch_UI_Text("js_help") + "</p>").appendTo("div[cmd='attr']");
    $("[name=attrhelp]").css("display", "none");
});

// Alle Hilfeabrufe verwenden die vorhandene lesende FHEMWEB-API und CSRF.
// Erfolgreiche Antworten sowie laufende Abrufe je Thema im Seiten-RAM halten.
var mswHelpCache = new Map(), mswNativeHelpTicket = 0, mswHelpDialogTicket = 0;
function MSwitch_Help_Text(key,fallback) {
    var value = MSwitch_UI_Text(key);
    return !value || value === '['+key+']' ? fallback : value;
}
function MSwitch_Help_Request(kind,key) {
    key = key || '';
    var root = document.getElementById('msw-modern-root');
    var language = root && root.getAttribute('data-language');
    var cacheKey = JSON.stringify([devicename,language,kind,key]);
    if (mswHelpCache.has(cacheKey)) return mswHelpCache.get(cacheKey);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','get '+devicename+' uiHelp '+kind+(key ? ' '+key : ''));
    url.searchParams.set('XHR','1');
    var controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
    var timeout = controller ? setTimeout(function () {controller.abort();},15000) : null;
    var options = {credentials:'same-origin',cache:'no-store'};
    if (controller) options.signal = controller.signal;
    var promise = window.MSwitchTransport.request(url.href,options).then(function (response) {
        if (!response.ok) throw new Error('HTTP '+response.status);
        return response.json();
    }).then(function (result) {
        if (!result || result.device !== devicename || result.kind !== kind || result.key !== key ||
            (language && String(result.language).toLowerCase() !== language.toLowerCase()) ||
            typeof result.text !== 'string' || (result.found !== '0' && result.found !== '1'))
            throw new Error('Invalid help response');
        return result.found === '1' ? result.text : null;
    }).catch(function (error) {
        mswHelpCache.delete(cacheKey); // Fehler werden beim naechsten Klick erneut versucht.
        throw error;
    }).finally(function () {if (timeout) clearTimeout(timeout);});
    mswHelpCache.set(cacheKey,promise);
    return promise;
}
function MSwitch_Help_Inline(raw) {
    // Technische Platzhalter wortwoertlich, nur bekannte Format-Tags zulassen.
    return String(raw).split(/\r?\n/).map(MSwitch_Modern_HelpInline).join('<br>');
}
function MSwitch_Help_Native(kind,select) {
    if (HELPMODE == '0') return;
    var key = select.value, ticket = ++mswNativeHelpTicket;
    var target = $(kind === 'attr' ? '[name=attrhelp]' : '[name=sethelp]');
    $(kind === 'attr' ? '[name=sethelp]' : '[name=attrhelp]').hide();
    target.show().text(MSwitch_Help_Text('js_help_loading','Loading help…'));
    MSwitch_Help_Request(kind,key).then(function (raw) {
        if (ticket !== mswNativeHelpTicket || select.value !== key) return;
        if (raw === null) target.text(MSwitch_UI_Text('js_help_missing'));
        else target.html(MSwitch_Help_Inline(raw));
    }).catch(function () {
        if (ticket === mswNativeHelpTicket && select.value === key)
            target.text(MSwitch_Help_Text('js_help_failed','Help could not be loaded. Please try again.'));
    });
}
// Delegiert, damit von FHEMWEB erneuerte SET/GET/Attribut-Dropdowns weiter funktionieren.
$(document).on('change','select',function () {
    var kind = ['set','get','attr'].find(function (entry) {return this.id === 'sel_'+entry+devicename;},this);
    if (kind) MSwitch_Help_Native(kind,this);
});

// -----------------------------------------------------------------------------
// Initialisierung der MSwitch-Detailansicht
// -----------------------------------------------------------------------------

function teststart() {
    const logArea=document.querySelector('textarea[id="log"][name="log"]');
    if(logArea) {
        MSwitch_logBuffer(logArea);
        MSwitch_logFilter(logArea);
        MSwitch_logTechnical(logArea);
    }
    // Startfunktionen der Detailansicht ausführen.

    const shortarray1 = ['.Device_Affected_Details_new', '.sysconf', '.AttrList', '.Trigger_condition', '.Device_Events'];

    for (const element of shortarray1) {
        //alert(element);

        if ($('div[informid="' + devicename + '-' + element + '"]').length > 0) {
            var disp = $('div[informid="' + devicename + '-' + element + '"]').html();
            var res;
            if (disp.length > 35) {
                res = disp.substring(0, 35);
                $('div[informid="' + devicename + '-' + element + '"]').html(res + MSwitch_UI_Text("js_truncated"));
            }
            /* else
            {
                res = disp;
                $('div[informid="'+devicename+'-'+element+'"]').html(res);
            } */

        }
    }

    if ($('#disp').length > 0) {
        var disp = $('#disp').html();
        var res;
        if (disp.length > 15) {
            res = disp.substring(0, 15);
        }
        $('#disp').html(res + MSwitch_UI_Text("js_truncated"));
    }

    // Eventmonitor initialisieren.
    $("#log2").text("");
    $("#log1").text("");
    $("#log3").text("");
    //var field = $('<br><select style="width: 30em;" size="5" id ="lf" multiple="multiple" name="lf" size="6"  onclick="javascript:transferevent()" ></select>');
    //$(field).appendTo('#log2');

    events = new Array;

    // Vorbereitung der Geräteauswahl und Umbenennungsfunktion.
    if (debug == 'on') {
        console.debug(devicename + ' Debug MSwitchweb an')
    };

    ALLDEVICESALIAS.unshift("");

    // Dubletten aus der Gerätetyp-Liste entfernen.
    const ACTIVEMOD = ALLDEVICESTYPE.filter(function (ele, pos) {
        return ALLDEVICESTYPE.indexOf(ele) == pos;
    })
    ACTIVEMOD.unshift(".*");
    var selectElement = document.getElementById('modtype');
    for (var key in ACTIVEMOD) {
        if (ACTIVEMOD[key] == "") {
            continue;
        }
        var option = new Option(ACTIVEMOD[key], ACTIVEMOD[key]);
        selectElement.options[key] = option;
    }

    var selectElement = document.getElementById('affected_third_devices');
    for (var key in ALLDEVICESSELECTED) {
        if (ALLDEVICESSELECTED[key] == "") {
            continue;
        }
        var option = new Option(ALLDEVICESSELECTED[key], ALLDEVICESSELECTED[key]);
        selectElement.options[key] = option;
    }

    var selectElement = document.getElementById('affected_second_devices');
    for (var key in ALLDEVICES) {
        if (ALLDEVICESALIAS[key] != "") {
            var option = new Option(ALLDEVICES[key] + " (a:" + ALLDEVICESALIAS[key] + ")", ALLDEVICES[key]);
        } else {
            var option = new Option(ALLDEVICES[key], ALLDEVICES[key]);
        }

        selectElement.options[key] = option;
    }
    var select = document.getElementById('affected_third_devices');
    var length = select.options.length;
    if (length < 1) {
        $(affected_third_devices).css("width", "175px");
    }

    //alert(DEVICETOTRIGGERSELECT);
    var selectElement = document.getElementById('trigdevnew');
    for (var key in ALLDEVICESTOTRIGGER) {
        if (ALLDEVICESTOTRIGGER[key] == "") {
            continue;
        }
        var option = new Option(ALLDEVICESTOTRIGGERZUSATZ[key], ALLDEVICESTOTRIGGER[key]);
        selectElement.options[key] = option;
        if (ALLDEVICESTOTRIGGER[key] == DEVICETOTRIGGERSELECT) {
            selectElement.options[key].selected = true;
        }
    }

    // Eingabefelder für die Geräteumbenennung bereitstellen.
    if (RENAME == 'on') {
        //alert("RENAME");

        var r1 = $('<input type="button" value="' + RENAMEBUTTON + '" onclick=" javascript: newname() "/>');
        var r2 = $('<input type="button" value="' + RELOADBUTTON + '" onclick=" javascript: reload() \"/>');
        var r3 = $('<input type="text" id = "newname" value="' + devicename + '"/>');
        $(".col1").text("");
        $(r3).appendTo('.col1');
        $(r2).appendTo('.col1');
        $(r1).appendTo('.col1');
    }

    // Nur die geschlossene Variablenhilfe vorbereiten; Werte erst beim Oeffnen.
    varinf = '<details class="msw-vars-help"><summary>' + MSwitch_UI_TextAttr("js_vars") +
        '</summary><div class="msw-vars-grid"></div></details>';
    // Gerätehilfe in FHEMWEB ersetzen.

    $.each($(".detLink"), function (test) {
        var htmlString = $(this).html();
        if (htmlString == '<a href="#">Help for MSwitch</a>') {
            $(this).html('<a href=\"javascript: fullhelp()\">' + MSwitch_UI_Text("js_help_link") + '</a>');
        }
    });

    // &nbsp;<a href=\"javascript: raw()\">Raw definition</a>
    // <a href=\"javascript: reset(\'check\')\">Reset this device ('+devicename+')</a>&nbsp;&nbsp;

    var $el = $("#moreCmds");
    $el.empty();
    // Zusätzliches Befehlsmenü neu aufbauen.
    $el.append($("<option></option>").attr("new-cmd", "...").text("..."));
    $el.append($("<option></option>").attr("new-cmd", "rawDef").attr("value", "Raw definition").text(MSwitch_UI_Text("js_rawdef")));
    $el.append($("<option></option>").attr("new-cmd", "reset").attr("value", "Reset device").text(MSwitch_UI_Text("js_reset")));
    $el.append($("<option></option>").attr("data-cmd", "style iconFor " + devicename).attr("value", "Select icon").text(MSwitch_UI_Text("js_icon")));
    $el.append($("<option></option>").attr("data-cmd", "style showDSI " + devicename).attr("value", "Extend devStateIcon").text(MSwitch_UI_Text("js_dsi")));
    $el.append($("<option></option>").attr("data-cmd", "delete " + devicename).attr("value", "Delete " + devicename).text(MSwitch_UI_Text("js_delete") +
        " " + devicename));

    // Hilfebereich zur Detailansicht hinzufügen.
    r4 = $('<br><div id="helptext">' + MSwitch_UI_Text("js_help_text") + '<\div>');
    $(r4).appendTo("#content");
    $("#helptext").css("display", "none");

    // EXEC1: übergebene Initialisierungsdaten verarbeiten.

    if (EXEC1 == '1') {
        //alert('aus java '+EXEC1);
        if (debug == 'on') {
            console.debug('EXEC1')
        };
        var affected = document.getElementById('affected').value;
        var devices = affected.split(",");
        var i;
        var len = devices.length;
        for (i = 0; i < len; i++) {
            testname = devices[i].split("-");
            if (testname[0] == "FreeCmd") {
                continue;
            }
            sel = devices[i] + '_on';
            sel1 = devices[i] + '_on_sel';
            sel2 = 'cmdonopt' + devices[i] + '1';
            sel3 = 'cmdseton' + devices[i];
            aktcmd = document.getElementById(sel).value;
            aktset = document.getElementById(sel3).value;

            if (debug == 'on1') {
                console.debug('document: ' + document.getElementById(sel).value + '\n sel: ' + sel1 + '\n aktset: ' + aktset +
                    '\n sel12: ' + sel2)
            }

            activate(document.getElementById(sel).value, sel1, aktset, sel2);
            sel = devices[i] + '_off';
            sel1 = devices[i] + '_off_sel';
            sel2 = 'cmdoffopt' + devices[i] + '1';
            sel3 = 'cmdsetoff' + devices[i];
            aktcmd = document.getElementById(sel).value;
            aktset = document.getElementById(sel3).value;

            if (debug == 'on1') {
                console.debug(document.getElementById(sel).value + ' ' + sel1 + ' ' + aktset + ' ' + sel2)
            }

            activate(document.getElementById(sel).value, sel1, aktset, sel2);
        }
    }

    var x = document.getElementsByClassName('randomidclass');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        randomdev.push(t);
    }

    // -----------------------------------------------------------------------------

    globaldetails2 = 'undefined';

    var x = document.getElementsByClassName('devdetails2');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        globaldetails2 += document.getElementById(t).value;
    }

    var globaldetails = 'undefined';
    var x = document.getElementsByClassName('devdetails');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        globaldetails += document.getElementById(t).value;

        document.getElementById(t).onchange = function () {
            var changedetails;
            var y = document.getElementsByClassName('devdetails');
            for (var i = 0; i < y.length; i++) {
                var t = y[i].id;
                changedetails += document.getElementById(t).value;
            }
            if (changedetails != globaldetails) {
                globallock = ' unsaved device actions';
                ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(lock,);
                randomdev.forEach(lock);
            }
            if (changedetails == globaldetails) {
                ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(unlock,);
                randomdev.forEach(unlock);
            }
        }
    }

    MSwitch_Trigger_Bind();
    if (MSwitch_EventSave_State(document) === 'on') MSwitch_LiveEventSchedule();

    // Gespeicherten ID-Filter berücksichtigen.
    var cookie = getCookieValue("Mswitch_ids_" + devicename);
    if (cookie == "") {} else {
        document.getElementById('aw_showid1').value = cookie;
        $("[name=noshow]").css("display", "none");
        allids = cookie.split(",");

        for (i = 0; i < allids.length; i++) {
            test = "[idnumber=" + allids[i] + "]";
            $(test).css("display", "block");
        }
    }

    return;
} // Ende der Startfunktionen

// -----------------------------------------------------------------------------
// Eventmonitor und Debug-Ausgabe
// -----------------------------------------------------------------------------

// Den Monitor gezielt an der aktuellen Event-Karte initialisieren.
var mswEventMonitorPaused = false;
function MSwitch_EventMonitor_Set(monitor, previousEvents, paused) {
    if (!monitor) return null;
    var table = monitor.closest('table');
    if (!table) return null;
    var log1 = table.querySelector('#log1'), log2 = table.querySelector('#log2'), log3 = table.querySelector('#log3');
    if (!log1 || !log2 || !log3) return null;
    log1.textContent = '';
    log2.textContent = '';
    log3.textContent = '';
    events = [];
    mswEventMonitorPaused = !!(monitor.checked && paused);
    if (!monitor.checked) return null;
    log1.textContent = MSwitch_UI_Text("js_events_live");
    var pause = document.createElement('button');
    pause.type = 'button';
    pause.className = 'msw-event-pause';
    function updatePauseButton() {
        var label = mswEventMonitorPaused
            ? MSwitch_Trigger_Text('js_eventmonitor_resume','Resume event monitor')
            : MSwitch_Trigger_Text('js_eventmonitor_pause','Pause event monitor');
        pause.textContent = (mswEventMonitorPaused ? '\u25B6 ' : '\u23F8 ') + label;
        pause.setAttribute('aria-pressed',String(mswEventMonitorPaused));
        pause.title = label;
    }
    pause.addEventListener('click',function () {
        mswEventMonitorPaused = !mswEventMonitorPaused;
        updatePauseButton();
    });
    updatePauseButton();
    log1.appendChild(pause);
    var list = document.createElement('select');
    list.id = 'lf';
    list.name = 'lf';
    list.multiple = true;
    list.size = 6;
    list.style.width = '30em';
    list.addEventListener('change',transferevent);
    log2.appendChild(document.createElement('br'));
    log2.appendChild(list);
    var clear = document.createElement('button');
    clear.type = 'button';
    clear.className = 'msw-event-clear';
    clear.textContent = MSwitch_Trigger_Text('js_eventmonitor_clear','Clear window');
    clear.addEventListener('click',function () {
        list.replaceChildren();
        list.mswChars=0;
        log3.textContent='';
        events = [];
    });
    log1.appendChild(clear);
    list.mswNote=log3;
    (previousEvents || []).forEach(function (event) {
        MSwitch_monitorAdd(list,event);
    });
    return list;
}

// Permanenter Eventspeicher: nur serverseitig bestaetigte neue Optionen
// ergaenzen. Monitorpause, Auswahlwerte, Dirty-Baselines und Eventhandler
// bleiben unveraendert. Keine zusaetzliche Speicherung im Browser.
var mswOptionIndex = new WeakMap();
var mswLiveEventTimer = null, mswLiveEventEpoch = 0, mswLiveEventInFlight = false, mswLiveEventRetry = 0;
function MSwitch_LiveEventInvalidate() {
    mswLiveEventEpoch++;
    mswLiveEventRetry = 0;
}
function MSwitch_LiveEventAppend(payload) {
    var root = document.getElementById('msw-modern-root');
    if (!root || payload.device !== devicename || payload.source !== mswTriggerSavedSource ||
        MSwitch_EventSave_State(document) !== 'on' || typeof payload.events !== 'string') return;
    var values = Array.from(new Set(payload.events.split('#[tr]').filter(function(value) {
        return value && value !== 'no_trigger' && value !== 'match_sequenz';
    })));
    if (!values.length) return;
    root.querySelectorAll('select#trigon,select#trigoff,select#trigcmdon,select#trigcmdoff,select#eventtest,select[id^="ideventNR"],select[id^="checkon"],select[id^="checkoff"]').forEach(function(field) {
        var general = !/^(trigon|trigoff|trigcmdon|trigcmdoff)$/.test(field.id);
        var index=mswOptionIndex.get(field);
        if(!index || index.length!==field.options.length || index.first!==field.options[0]){
            index={first:field.options[0],length:field.options.length,values:new Set(Array.from(field.options,function(o){return o.value}))};
            mswOptionIndex.set(field,index);
        }
        var known=index.values;
        var selected = field.selectedIndex;
        values.forEach(function(value) {
            // Entspricht den beiden serverseitigen Optionsvorlagen.
            value = value.replace(/\[bs\]/g,'|');
            if (general) value = value.trimEnd();
            if (!value || known.has(value)) return;
            field.add(new Option(value,value,false,false));
            known.add(value);index.length=field.options.length;index.first=field.options[0];
        });
        // Kein automatisches Waehlen eines neu eingegangenen Events.
        field.selectedIndex = selected;
    });
}
function MSwitch_LiveEventSchedule() {
    if (mswLiveEventTimer !== null) return;
    mswLiveEventTimer = setTimeout(function() {
        mswLiveEventTimer = null;
        if (!document.getElementById('msw-modern-root')) return;
        if (MSwitch_Section_Conflict() || mswLiveEventInFlight) { MSwitch_LiveEventSchedule(); return; }
        if (MSwitch_EventSave_State(document) !== 'on') return;
        var epoch = mswLiveEventEpoch;
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('cmd','get '+devicename+' liveEventChoices');
        url.searchParams.set('XHR','1');
        mswLiveEventInFlight = true;
        window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'}).then(function(response) {
            if (!response.ok) throw new Error('HTTP '+response.status);
            return response.json();
        }).then(function(payload) {
            // Keine alten Optionen nach Loeschen/Triggerwechsel wieder einfuegen.
            if (epoch !== mswLiveEventEpoch || MSwitch_Section_Conflict()) { MSwitch_LiveEventSchedule(); return; }
            if (payload.device !== devicename || payload.state !== 'on' || payload.source !== mswTriggerSavedSource) return;
            MSwitch_LiveEventAppend(payload);
            mswLiveEventRetry = 0;
        }).catch(function() {
            if (++mswLiveEventRetry <= 2) MSwitch_LiveEventSchedule();
            else MSwitch_UI_Feedback('msw-live-events-status',MSwitch_Trigger_Text('js_live_events_failed','Could not update saved event choices.'),'warning',7000);
        }).finally(function() { mswLiveEventInFlight = false; });
    },400);
}
function MSwitch_LiveStoredEvents(payload) {
    if (!payload || payload.device !== devicename || !document.getElementById('msw-modern-root')) return;
    if (MSwitch_Section_Conflict()) {
        // Ein anderer Speichervorgang kann die Selects ersetzen oder die Liste loeschen.
        // Danach nur den aktuellen Serverstand abgleichen, keine alten Deltas wiederholen.
        MSwitch_LiveEventSchedule();
        return;
    }
    MSwitch_LiveEventAppend(payload);
}

// Fügt ein neues, noch nicht angezeigtes Event in den aktiven Eventmonitor ein.
function writeevent(line) {
    var monitor = document.getElementById('eventmonitor');
    if (!monitor || !monitor.checked || mswEventMonitorPaused) return;
    var table = monitor.closest('table');
    if (!table) return;
    var list = table.querySelector('#lf') || MSwitch_EventMonitor_Set(monitor);
    if (!list || typeof events === "undefined" || !Array.isArray(events)) return;
    var encodedline = decodeURIComponent(line);
    MSwitch_monitorAdd(list,encodedline);
}

// Only the transient selection list. Never edit saved trigger choices.
function MSwitch_monitorAdd(list,value) {
    if (!value || events.includes(value)) return;
    function notice(){
        if(list.mswNote && !list.mswNote.textContent)
            list.mswNote.textContent=MSwitch_Trigger_Text('js_monitor_limit','Live list limited to 250 events / 65536 characters.');
    }
    if(value.length>65536){notice();return}
    let size=list.mswChars||0;
    while(events.length>=250 || size+value.length>65536){
        // Preserve the user's current selection for transfer.
        const index=events.findIndex((_,i)=>!list.options[i].selected);
        notice();
        if(index<0)return;
        size-=events.splice(index,1)[0].length;
        list.mswChars=size;
        list.remove(index);
    }
    events.push(value);
    list.mswChars=size+value.length;
    list.add(new Option(value,value));
}

// Bound the queue at receipt, even if a background tab never gets a frame.
// One timer per active log, no polling. Keep complete multiline entries.
function MSwitch_logBuffer(area){
    if(area.mswBuffer)return area.mswBuffer;
    const entries=[];
    let size=0,timer=null,frame=null,limited=area.dataset.mswTail==='1';
    const note=document.createElement('small');
    area.before(note);
    function push(text){
        if(!text)return;
        if(text.length>131072){limited=true;return}
        entries.push({text});size+=text.length+1;
        while(entries.length>500 || size>131073){
            limited=true;size-=entries.shift().text.length+1;
        }
    }
    function sync(){
        if(area.mswTreeOnly)return;
        area.value=area.mswTechnical?.original.checked?entries.map(e=>e.text).join('\n'):entries.map(e=>e.text.replace(/(AUFRUF ENDE [^\n]*)\n+\-{20,}\s*$/,'$1\n────────')).join('\n');
        note.textContent=limited?(window.MSwitch_UI_Texts?.trace_limit||'Live log limited to 500 entries / 131072 characters.'):'';
    }
    function flush(){
        frame=null;
        if(area.isConnected===false||area.mswTreeOnly)return;
        sync();
        area.mswTechnical?.update();
        if(area.mswFilter && area.dataset.mswDiagnostic!=='1')area.mswFilter.update();
        else if(document.getElementById('autoscroll')?.checked)area.scrollTop=area.scrollHeight;
    }
    function append(text){
        push(text);
        if(timer===null && frame===null)timer=setTimeout(()=>{
            timer=null;frame=requestAnimationFrame(flush);
        },250);
    }
    function clear(){
        entries.length=0;size=0;limited=false;
        if(timer!==null)clearTimeout(timer);
        if(frame!==null)cancelAnimationFrame(frame);
        timer=frame=null;sync();area.mswFilter?.clear();area.mswTechnical?.update();
    }
    for(const text of area.value.split(/\n(?=\d{4}-\d\d-\d\d \d\d:\d\d:\d\d \[[\d+]+\] )/))push(text);
    sync();
    return area.mswBuffer={entries,append,clear,sync,resume:flush};
}

// Display adapter only. Keep the original text, payload lines and log file intact.
function MSwitch_logTechnical(area){
    if(!area || area.mswTechnical || !['6','6+7','6+8'].includes(area.dataset.mswLevel))return;
    const buffer=MSwitch_logBuffer(area);
    const box=document.createElement('div');
    box.className='msw-technical';
    const make=(parent,tag,cls,text)=>{
        const el=document.createElement(tag);el.className=cls;
        if(text!=null)el.textContent=text;
        parent.append(el);return el;
    };
    make(box,'style','',`
    .msw-technical{min-width:0;max-width:100%;margin:8px 0}
    .msw-technical [hidden],.msw-technical[hidden]{display:none!important}
    .msw-technical .original{display:flex;align-items:center;gap:8px;cursor:pointer;font-size:.92em;min-height:40px}
    .msw-technical .original input{width:20px;height:20px;accent-color:var(--msw-accent,auto);margin:0}
    .msw-technical .records{box-sizing:border-box;resize:vertical;overflow:auto;min-width:0;width:100%;height:clamp(280px,48vh,580px);border:1px solid var(--msw-border,#aaa);border-radius:6px;color:var(--msw-ink,inherit);background:var(--msw-bg,transparent);overflow-wrap:anywhere;line-height:1.45}
    .msw-technical .record{padding:9px 11px;min-width:0}
    .msw-technical .record+.record{border-top:1px solid var(--msw-border,#aaa)}
    .msw-technical .mark{background:var(--msw-soft,transparent)}
    .msw-technical .meta{display:flex;flex-wrap:wrap;gap:3px 12px;align-items:baseline;color:var(--msw-muted,inherit);font-size:13px;font-variant-numeric:tabular-nums}
    .msw-technical .meta>*{min-width:0;max-width:100%}
    .msw-technical .routine{font-weight:600;color:var(--msw-accent,inherit)}
    .msw-technical .body{font:14px/1.5 ui-monospace,Consolas,monospace;white-space:pre-wrap;overflow-wrap:anywhere;tab-size:4;margin-top:3px}
    `);
    const label=make(box,'label','original');
    const original=make(label,'input','');original.type='checkbox';
    make(label,'span','',window.MSwitch_UI_Texts?.trace_raw||'Originaltext anzeigen');
    const view=make(box,'div','records');view.tabIndex=0;
    view.setAttribute('aria-label',area.getAttribute('aria-label')||'Log');
    let prior=[];
    function format(text){
        const header=text.match(/^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) \[([\d+]+)\] (TECHNIK|ENTSCHEIDUNG|DIAGNOSE) \| ([^|\n]*) \| (?:ID (\d+\.\d+-\d+) \| )?(?:TEST ([^|\n]+) \| )?([^|\n]*) \| /);
        const mark=!header && text.match(/^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) \[([\d+]+)\] [=!]+ AUFRUF (START|ENDE) \| ([^|\n]+) \| ([^|\n]+) \| ID (\d+\.\d+-\d+)(.*?) [=!]+(?:\n+[-]+)?\s*$/);
        const row=make(view,'div',mark?'record mark':'record');
        if(!mark&&!header){make(row,'div','body',text);return}
        const meta=make(row,'div','meta'),h=header||mark;
        make(meta,'span','',h[1]+' ['+h[2]+']');
        if(mark){
            make(meta,'strong','routine',mark[3]+' · '+mark[5].replace(/^>>> | <<<$/g,''));
            make(meta,'span','',mark[4]+' · ID '+mark[6]);
            if(mark[7])make(row,'div','body',mark[7].replace(/^ \| /,'').replaceAll(' | ',' · '));
            return;
        }
        make(meta,'strong','routine',h[7]||h[3]);
        make(meta,'span','',h[4]+(h[5]?' · ID '+h[5]:'')+(h[6]?' · TEST '+h[6]:''));
        let body=text.slice(h[0].length);
        if(h[3]==='TECHNIK'){
            // Never strip symbols from arbitrary command lines or condition values.
            const lines=body.split('\n');
            const moduleEntry=lines.findIndex((line,i)=>i<2 && /^-{5,} (Moduleinstieg > |SUB )/.test(line));
            if(moduleEntry>=0){
                lines[moduleEntry]=lines[moduleEntry].replace(/^-+ | -+$/g,'');
                for(let i=moduleEntry+1;i<lines.length;i++)
                    lines[i]=lines[i].replace(/^(?:->|-) (?=[\wäöüÄÖÜ]+[\wäöüÄÖÜ ]*:)/,'');
            }
            lines[0]=lines[0].replace(/^\s*(?:->\s*)?[-_#]{3,}\s*(\d{3,})\s*$/,'L: $1')
                .replace(/^\s*(?:->+\s*(?:--->\s*)?|### |----- > |----- |---- |\*{6} )(?=[\wäöüÄÖÜ])/,'')
                .replace(/^->-{5,} COUNTDOWN/,'COUNTDOWN')
                .replace(/^---(.+?)----(\d{3,})$/,'$1 · L: $2')
                .replace(/^--- (Execute sub .+?) --- L:/,'$1 · L:')
                .replace(/^ok bis hier \+{5}$/,'ok bis hier')
                .replace(/^!!! bevorstehende DEEPRECURSION/,'bevorstehende DEEPRECURSION');
            if(/^!{8,}$/.test(lines[0]) && /^ERROR /.test(lines[1]||'') && lines.at(-1)===lines[0]){
                lines.pop();lines.shift();
            }
            body=lines.join('\n');
        }
        make(row,'div','body',body);
    }
    function update(){
        if(area.mswTreeOnly)return;
        const raw=original.checked || area.dataset.mswDiagnostic==='1';
        view.hidden=raw;
        if(raw){area.style.removeProperty('display');return}
        area.style.setProperty('display','none','important');
        const entries=buffer.entries;
        const skip=entries.length?prior.indexOf(entries[0]):-1;
        if(skip<0){prior=[];view.replaceChildren()}
        else if(skip){
            for(let i=0;i<skip;i++)view.firstChild.remove();
            prior=prior.slice(skip);
        }
        for(let i=prior.length;i<entries.length;i++)format(entries[i].text);
        prior=entries.slice();
        if(document.getElementById('autoscroll')?.checked)view.scrollTop=view.scrollHeight;
    }
    original.onchange=()=>{
        if(original.checked)area.value=buffer.entries.map(e=>e.text).join('\n');
        update();
        if(original.checked && document.getElementById('autoscroll')?.checked)area.scrollTop=area.scrollHeight;
    };
    area.mswTechnical={update,original};
    area.before(box);
    area.closest('details')?.addEventListener('toggle',update);
    update();
}

// Device log: keep the original textarea for FHEMWEB and the diagnostic report.
// Only parse the structured first line. User commands and continuations stay text.
function MSwitch_logFilter(area) {
    if (!area || area.dataset.mswLevel!=='7' || area.mswFilter) return;
    const words = {
        lastdispatch:'Aktivität',incoming:'Letzter Eingang',checked:'Geprüft',sent:'Übergeben',multiple:'Mehrere Events im Aufruf',unknown:'Ursprung nicht im Log',nodispatch:'Keine Übergabe im Log',
        title:'Logfilter',reset:'Filter zurücksetzen',all:'Alle',none:'Keine Treffer',
        ids:'Zweig-IDs',call:'Aufruf-ID',general:'Zugehörige allgemeine Meldungen',
        search:'Freitext',cmd:'Befehlsweg',condition:'Bedingung',yes:'Erfüllt',no:'Nicht erfüllt',
        type:'Meldung',delay:'Verzögerung',repeat:'Wiederholung',error:'Fehler und Warnungen',
        source:'Auslöser',event:'Event',timer:'Timer',set:'Manuell / SET',
        only:'Nur diese ID',hide:'ID ausblenden',add:'ID hinzufügen',jump:'Zum Zweig',
        follow:'Ablauf verfolgen',exact:'Nur dieser Aufruf',back:'Alle Abläufe',
        close:'Schließen',limit:'Ältere Einträge nur in der Logdatei',empty:'Noch keine Zweig-IDs',
        hint:'Aufruf-ID anklicken, um dem Ablauf einschließlich Verzögerungen und Wiederholungen zu folgen.'
    };
    const t=k=>(window.MSwitch_UI_Texts||{})['trace_'+k] || words[k];
    function el(parent,tag,text) {
        const e=document.createElement(tag);
        if(text!=null)e.textContent=text;
        parent.append(e);
        return e;
    }
    function button(parent,text,fn){
        const b=el(parent,'button',text);
        b.type='button'; b.onclick=fn; return b;
    }
    const box=document.createElement('div');
    box.className='msw-trace';
    area.before(box);
    el(box,'style',`
    .msw-trace{min-width:0;max-width:100%;margin:8px 0;overflow-wrap:anywhere;container:mswtrace / inline-size}
    .msw-trace[hidden],.msw-trace button[hidden]{display:none!important}
    .msw-trace summary{cursor:pointer;font-weight:600;padding:9px 0;color:var(--msw-accent,inherit)}
    .msw-trace details[open] summary{border-bottom:1px solid var(--msw-border,#aaa)}
    .msw-trace .hint{display:block;font-size:.88em;line-height:1.4;margin:8px 0 12px;color:var(--msw-muted,inherit)}
    .msw-trace .incoming:not(:empty){font-size:.9em;padding:6px 0;color:var(--msw-accent,inherit)}
    .msw-trace .chips small.sent{color:var(--msw-accent,inherit)}
    .msw-trace .chips small:empty{display:none}
    .msw-trace .ids-title{font-weight:600;font-size:.92em}
    .msw-trace .controls{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin:8px 0}
    .msw-trace .controls>*{max-width:100%;min-width:0;box-sizing:border-box}
    .msw-trace .controls button,.msw-trace .fields select,.msw-trace .fields input[type=search]{
        appearance:auto;box-sizing:border-box;min-width:0;max-width:100%;min-height:40px;height:auto;
        border:1px solid var(--msw-border,#aaa);border-radius:6px;box-shadow:none;background:var(--msw-bg,transparent);
        color:var(--msw-ink,inherit);padding:7px 10px;margin:0;font:inherit;line-height:1.35;white-space:normal;overflow-wrap:anywhere}
    .msw-trace .controls button{cursor:pointer}
    .msw-trace .controls button:focus-visible{outline:2px solid var(--msw-accent,LinkText);outline-offset:1px}
    .msw-trace .controls.chips,.msw-trace .controls.fields{display:grid;align-items:stretch;grid-template-columns:minmax(0,1fr)}
    .msw-trace .chips button{width:100%;text-align:left;display:grid;grid-template-columns:4.2em minmax(0,1fr);
        align-items:center;gap:8px;padding:8px 10px;font-size:.94em}
    .msw-trace .chips .idtag{color:var(--msw-accent,LinkText);font-weight:600}
    .msw-trace .chips .target{min-width:0;line-height:1.35}
    .msw-trace .chips small{display:block;font-size:.9em;color:var(--msw-muted,inherit);margin-top:3px}
    .msw-trace .chips button[aria-pressed=true]{background:var(--msw-soft,#ddebd8);border-color:var(--msw-accent,LinkText)}
    .msw-trace .chips button[aria-pressed=true] .idtag:before{content:'✓ '}
    .msw-trace .controls.fields{margin:14px 0 8px;gap:10px}
    .msw-trace .fields label{display:flex;flex-direction:column;gap:4px;justify-content:end;font-size:.9em}
    .msw-trace .fields select,.msw-trace .fields input[type=search]{width:100%;font-size:16px}
    .msw-trace .fields label.general{flex-direction:row-reverse;justify-content:flex-end;align-items:center;grid-column:1/-1;gap:8px;min-height:36px;cursor:pointer}
    .msw-trace .general input{margin:0;flex:0 0 20px;width:20px;height:20px;accent-color:var(--msw-accent,auto)}
    .msw-trace .controls.bar button{flex:1 1 auto}
    .msw-trace .bar small:empty{display:none}
    .msw-trace .menu button{flex:1 1 130px}
    @container mswtrace (min-width:328px){
        .msw-trace .controls.fields{grid-template-columns:repeat(2,minmax(0,1fr))}
    }
    @container mswtrace (min-width:328px) and (max-width:449px){
        .msw-trace .fields label:nth-child(3),.msw-trace .fields label:nth-child(4){grid-column:1/-1}
    }
    @container mswtrace (min-width:620px){
        .msw-trace .controls.chips{grid-template-columns:repeat(2,minmax(0,1fr))}
        .msw-trace .controls.bar button{flex:0 1 auto}
    }
    @container mswtrace (min-width:900px){
        .msw-trace .controls.fields{grid-template-columns:repeat(4,minmax(0,1fr))}
        .msw-trace .fields label.search{grid-column:span 2}
    }
    @container mswtrace (max-width:619px){
        .msw-trace .controls button,.msw-trace .fields select,.msw-trace .fields input[type=search]{min-height:44px}
    }
    .msw-trace .stream .call-end{border-bottom:1px solid var(--msw-border,#aaa);margin-bottom:8px;padding-bottom:8px}
    .msw-trace .stream{width:100%;box-sizing:border-box;height:clamp(230px,40vh,460px);min-height:180px;resize:vertical;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere;border:1px solid var(--msw-border,#aaa);border-radius:6px;padding:9px;font:14px/1.5 monospace;background:var(--msw-bg,inherit);color:var(--msw-ink,inherit)}
    .msw-trace .stream button{display:inline!important;background:transparent!important;color:var(--msw-accent,inherit)!important;cursor:pointer;text-decoration:underline;font:inherit!important;padding:0!important;margin:0!important;border:0!important;width:auto!important;min-height:0!important}
    .msw-trace .menu{background:var(--msw-bg,Canvas);color:var(--msw-ink,CanvasText);border:1px solid var(--msw-border,#aaa);border-radius:6px;max-width:min(90vw,360px);padding:12px}
    .msw-trace .menu::backdrop{background:#0005}
    `);
    const panel=el(box,'details'), summary=el(panel,'summary');
    el(panel,'small',t('hint')).className='hint';
    const controls=p=>{const x=el(p,'div');x.className='controls';return x};
    el(panel,'div',t('ids')+' · '+t('lastdispatch')).className='ids-title';
    const incoming=el(panel,'div');
    incoming.className='incoming';
    const chips=controls(panel),fields=controls(panel);
    chips.className+=' chips';fields.className+=' fields';
    function field(k,values){
        const label=el(fields,'label',t(k));
        if(!values)label.className=k==='general'?'general':'search';
        const e=el(label,values?'select':'input');
        if(values) for(const v of ['all',...values])el(e,'option',t(v)||v).value=v==='all'?'':v;
        else e.type='search';
        e.oninput=()=>schedule(true);
        e.onkeydown=ev=>{if(ev.key==='Enter')ev.preventDefault()};
        return e;
    }
    const cmd=field('cmd',['CMD1','CMD2']),cond=field('condition',['yes','no']),
        kind=field('type',['delay','repeat','error']),src=field('source',['event','timer','set']),
        call=field('call'),query=field('search'),general=field('general');
    general.type='checkbox';general.checked=true;
    const bar=controls(box), back=button(bar,'',()=>{focus=null;schedule(true)}),
        reset=button(bar,t('reset'),clearFilters),status=el(bar,'small');
    bar.className+=' bar';
    const view=el(box,'div');view.className='stream';view.tabIndex=0;
    view.setAttribute('aria-label',area.getAttribute('aria-label')||'Log');
    const dialog=el(box,'dialog');dialog.className='menu';
    const chosen=new Set(), excluded=new Set();
    let focus=null, pending=0, force=true, previous=[],signature='';
    const buffer=MSwitch_logBuffer(area);
    function clearFilters(){
        chosen.clear();excluded.clear();focus=null;
        for(const e of [cmd,cond,kind,src,call,query])e.value='';
        general.checked=true;schedule(true);
    }
    function schedule(rebuild=false){
        force ||= rebuild;
        if(!pending) pending=requestAnimationFrame(render);
    }
    const rows=()=>Array.from(document.querySelectorAll("div[t='1'][name='noshow'][idnumber]"));
    const rowId=r=>String(Number(r.querySelector("select[name^='idreihe']")?.value||r.getAttribute('idnumber')));
    function jump(id){
        const row=rows().find(r=>rowId(r)===id);
        if(!row)return;
        document.querySelector('#mswitch-id-filter [data-filter-id="'+id+'"]')?.click();
        for(let p=row;p;p=p.parentElement)if(p.tagName==='DETAILS')p.open=true;
        row.scrollIntoView({block:'center'});
    }
    function menu(id,isCall){
        dialog.replaceChildren();
        el(dialog,'strong',(isCall?t('call'):'ID')+' '+id);
        const actions=controls(dialog);
        function action(k,fn){button(actions,t(k),()=>{dialog.close();fn();schedule(true)})}
        if(isCall){
            for(const mode of ['follow','exact'])action(mode,()=>{focus={id,mode};call.value=''});
        }else{
            action('only',()=>{chosen.clear();excluded.clear();chosen.add(id)});
            action('add',()=>{excluded.delete(id);chosen.add(id)});
            action('hide',()=>{chosen.delete(id);excluded.add(id)});
            if(rows().some(r=>rowId(r)===id))action('jump',()=>jump(id));
        }
        action('reset',clearFilters);action('close',()=>{});
        dialog.showModal();
    }
    function parse(raw){
        const h=raw.split('\n',1)[0], parts=h.split(' | ');
        const marker=/AUFRUF (START|ENDE)/.test(parts[0]);
        const cid=(parts[marker?3:2]||'').match(/^ID (\d+\.\d+-\d+)\b/)?.[1];
        const start=marker?parts.length:3+(cid?1:0)+(parts[3]?.startsWith('TEST ')?1:0);
        const body=parts.slice(start).join(' | ');
        const safe=body.split(/(?:^|\| )(?:Event|Befehl|Prüfe Aktion|Event empfangen):/i)[0];
        const id=safe.match(/\bID\s*:?\s*(\d+)\b(?![.-])/i)?.[1];
        const link=marker?(h.match(/Ursprungs-Aufruf (\d+\.\d+-\d+)/)||h.match(/Eltern-Aufruf (\d+\.\d+-\d+)/))?.[1]:null;
        return {raw,h,cid,id,link,body,marker,kind:marker?parts[2]||'':'',start};
    }
    // Follow only explicit call links. A check or scheduled timer is not a dispatch.
    function dispatches(records,parents,types){
        const requests=new Map(),events=new Map(),last=new Map(),checks=new Map();
        let entry='';
        const stamp=(r,label)=>r.h.slice(11,19)+' · '+label;
        for(const r of records){
            if(!r.cid)continue;
            if(r.marker){
                if(/AUFRUF START/.test(r.h) && /^(SET |TIMER\b)/.test(r.kind))entry=stamp(r,r.kind);
                continue;
            }
            const req=r.body.match(/^CMD[12] \| ANGEFORDERT \| Quelle: (\w+) \| Event: (.*?) \| IDs: /);
            if(req)requests.set(r.cid,req);
            if(r.body.startsWith('Event empfangen: ')){
                const value=r.body.slice(17).trim();
                entry=stamp(r,value);
                events.set(r.cid,events.has(r.cid)&&events.get(r.cid)!==value?null:value);
            }
            const m=r.body.match(/^(CMD[12]) \| AUSFÜHRUNG: an FHEM\/Perl übergeben \| ID (\d+) \| (.+)$/);
            const check=r.body.match(/^(CMD[12]) \| [^|]+ \| ID (\d+) \| Prüfe Aktion:/);
            if(check)checks.set(check[2],{cid:r.cid,cmd:check[1],time:r.h.slice(11,19)});
            if(m){
                last.set(m[2],{cid:r.cid,cmd:m[1],via:m[3],time:r.h.slice(11,19)});
                checks.delete(m[2]);
            }
        }
        for(const item of [...last.values(),...checks.values()]){
            let id=item.cid,source='',hint='';
            for(let n=0;id && n<=parents.size;n++,id=parents.get(id)){
                const req=requests.get(id),kind=types.get(id)||'';
                if(req){
                    hint=req[1];
                    if(hint==='event' && req[2].trim()){source=t('event')+' · '+req[2].trim();break}
                }
                if(/^SET\s/i.test(kind)||/^TIMER\b/i.test(kind)){source=kind;break}
                if(kind==='NOTIFY'){
                    const value=events.get(id);
                    source=value?t('event')+' · '+value:value===null?t('multiple'):t('event');
                    break;
                }
            }
            if(!source)source=({event:t('event'),timer:t('timer'),set:'SET'})[hint]||t('unknown');
            const via=/^(Delay|Wiederholung)$/.test(item.via)?' · '+item.via:'';
            item.label=item.time+' · '+item.cmd+via+' · '+(source.length>160?source.slice(0,159)+'…':source);
        }
        const headline=entry?t('incoming')+' · '+(entry.length>180?entry.slice(0,179)+'…':entry):'';
        if(incoming.textContent!==headline)incoming.textContent=headline;
        return {last,checks};
    }
    function paint(r){
        const node=document.createElement('span');
        node.style.display='block';
        let offset=0;
        for(const [id,isCall] of [[r.cid,true],[r.id,false]]){
            if(!id)continue;
            const re=isCall?/\bID \d+\.\d+-\d+/:/\bID\s*:?\s*\d+\b/i;
            const m=re.exec(r.h.slice(offset));
            if(!m || !m[0].endsWith(id))continue;
            node.append(r.raw.slice(offset,offset+m.index));
            const b=button(node,m[0],()=>menu(id,isCall));
            b.title=isCall?t('follow'):t('ids');
            offset+=m.index+m[0].length;
        }
        let tail=r.raw.slice(offset);
        if(r.marker && /AUFRUF ENDE/.test(r.h) && /\n-{20,}\s*$/.test(tail)){
            tail=tail.replace(/\s*-{20,}\s*$/,'');
            node.className='call-end';
        }
        node.append(tail);view.append(node);
    }
    function render(){
        pending=0;
        if(box.hidden||area.mswTreeOnly)return;
        const at=view.scrollTop;
        const records=buffer.entries.map(e=>e.parsed||(e.parsed=parse(e.text)));
        const parents=new Map(),types=new Map(),names=new Map();
        const ids=new Set([...chosen,...excluded]);
        for(const r of rows()){
            const id=rowId(r);if(!/^\d+$/.test(id))continue;
            ids.add(id);
            const title=r.querySelector('.mswitch-id-title')?.textContent.trim();
            if(title){
                if(!names.has(id))names.set(id,new Set());
                names.get(id).add(title);
            }
        }
        for(const [id,titles] of names)names.set(id,[...titles].join(' · '));
        for(const r of records){
            if(r.id)ids.add(r.id);
            if(r.cid&&r.marker){
                if(r.link)parents.set(r.cid,r.link);
                types.set(r.cid,r.kind);
            }
        }
        const roots=new Map();
        function root(id){
            if(!id)return '';
            if(roots.has(id))return roots.get(id);
            const path=new Set();
            while(parents.has(id)&&!path.has(id)){path.add(id);id=parents.get(id)}
            for(const p of path)roots.set(p,id);
            return id;
        }
        const latest=dispatches(records,parents,types);
        const list=[...ids].sort((a,b)=>a-b);
        const sig=JSON.stringify([list,[...chosen],[...excluded],[...names]]);
        if(sig!==signature){
            signature=sig;chips.replaceChildren();
            if(!list.length)el(chips,'small',t('empty'));
            for(const id of list){
                const b=button(chips,'',()=>{
                    if(excluded.has(id))excluded.delete(id);
                    else if(chosen.has(id))chosen.delete(id);else chosen.add(id);
                    schedule(true);
                });
                el(b,'span','ID '+id).className='idtag';
                const target=el(b,'span',names.get(id)||'');
                target.className='target';
                b.mswCheck=el(target,'small');b.mswCheck.className='cause';
                b.mswSent=el(target,'small');b.mswSent.className='sent';
                b.mswId=id;
                b.setAttribute('aria-pressed',String(chosen.has(id)));
                if(excluded.has(id))b.style.textDecoration='line-through';
            }
        }
        // Update just the secondary line. Keep focus and button identity on live updates.
        for(const b of chips.children){
            if(!b.mswId)continue;
            const check=latest.checks.get(b.mswId),sent=latest.last.get(b.mswId);
            const first=check?t('checked')+' · '+check.label:'';
            const second=sent?t('sent')+' · '+sent.label:check?'':t('nodispatch');
            if(b.mswCheck.textContent!==first)b.mswCheck.textContent=first;
            if(b.mswSent.textContent!==second)b.mswSent.textContent=second;
        }
        const selected=new Set(),search=query.value.toLowerCase(),needle=call.value.trim();
        const active=focus||chosen.size||excluded.size||!general.checked||cmd.value||cond.value||kind.value||src.value||needle||search;
        const cmdMatch=cmd.value?new RegExp('\\b'+cmd.value+'\\b','i'):null;
        const result=records.filter(r=>{
            r.root=root(r.cid);
            if(focus && (focus.mode==='exact'?r.cid!==focus.id:r.root!==root(focus.id)))return false;
            if(needle && !r.cid?.includes(needle))return false;
            if(search&&!r.raw.toLowerCase().includes(search))return false;
            if(src.value&&!({event:/^NOTIFY/i,timer:/TIMER/i,set:/^SET\b/i}[src.value].test(types.get(r.root)||'')))return false;
            if(cmdMatch&&!cmdMatch.test(r.body+' '+r.kind))return false;
            if(cond.value){
                if(!/\bERFÜLLT\b/i.test(r.body)||(/NICHT ERFÜLLT/i.test(r.body)!==(cond.value==='no')))return false;
            }
            if(kind.value&&!({delay:/delay|verzöger/i,repeat:/wiederhol|repeat/i,error:/\b(?:fehler|warnung|error|warning)\b|fehlgeschlagen/i}[kind.value].test(r.raw+' '+(types.get(r.cid)||''))))return false;
            if(!r.id)return general.checked;
            if(excluded.has(r.id)||chosen.size&&!chosen.has(r.id))return false;
            if(r.root)selected.add(r.root);
            return true;
        }).filter(r=>!chosen.size||r.id||selected.has(r.root));
        summary.textContent=t('title')+(active?' · '+result.length+' / '+records.length:'');
        back.hidden=!focus;back.textContent=focus?t(focus.mode)+' · '+focus.id+' ×':'';
        reset.hidden=!active;
        status.textContent=[!result.length&&active?t('none'):''].filter(Boolean).join(' · ');
        // A rolling window normally only drops a prefix and adds a suffix.
        let skip=result.length?previous.indexOf(result[0]):-1;
        if(force || skip<0 || previous.length-skip>result.length ||
           previous.some((r,i)=>i>=skip && r!==result[i-skip])){
            view.replaceChildren();previous=[];
        }else if(skip){
            for(let i=0;i<skip;i++)view.firstChild.remove();
            previous=previous.slice(skip);
        }
        for(let j=previous.length;j<result.length;j++)paint(result[j]);
        previous=result;force=false;
        view.scrollTop=document.getElementById('autoscroll')?.checked?view.scrollHeight:at;
    }
    function pause(on){
        if(on && dialog.open)dialog.close();
        buffer.sync();
        box.hidden=on;
        if(on)area.style.removeProperty('display');
        else area.style.setProperty('display','none','important');
        schedule(true);
    }
    area.mswFilter={view,pause,update:()=>schedule(),clear:()=>schedule(true)};
    pause(area.dataset.mswDiagnostic==='1');
    area.closest('details')?.addEventListener('toggle',()=>schedule());
    panel.ontoggle=()=>schedule();
}

// Ergänzt das Debug-Log und berücksichtigt die Autoscroll-Einstellung.
function writedebug(line) {
    var textarea = document.querySelector('textarea[id="log"][name="log"]');
    if (!textarea) return;
    const buffer=MSwitch_logBuffer(textarea);
    for(const entry of arguments)buffer.append(decodeURIComponent(entry));
}

// -----------------------------------------------------------------------------
// Event-Verteiler: Einträge bearbeiten und speichern
// -----------------------------------------------------------------------------

function deletedistributor(line) {
    //alert(line);
    if (debug == 'on') {
        console.debug('deletedistributor')
    };

    document.getElementById('aw_dist1').style.display = 'none';
    document.getElementById('line1-' + line).innerHTML = '';
    document.getElementById('line2-' + line).innerHTML = '';
    checkdistricode()
    return;
}

function adddistributor() {
    if (debug == 'on') {
        console.debug('adddistributor')
    }; //alert('line');

    document.getElementById('aw_dist1').style.display = 'none';

    var add = $("#rawcode").html();
    add = add.replace(/LINENUMBER/gi, DISTRIBUTLINES);
    add = add.replace(/line1-/gi, "line1-" + DISTRIBUTLINES);
    add = add.replace(/line2-/gi, "line2-" + DISTRIBUTLINES);
    add = add.replace(/ideventNR/gi, "ideventNR" + DISTRIBUTLINES);
    add = add.replace(/ideventCMD/gi, "ideventCMD" + DISTRIBUTLINES);
    add = add.replace(/ideventID/gi, "ideventID" + DISTRIBUTLINES);
    DISTRIBUTLINES++;
    var old = $("#Distributor").html();
    old = old.replace(/<!--newline-->/gi, add + "<!--newline-->");
    $("#Distributor").html(old);
    checkdistricode()
    return;
}

// Event-Verteiler in der bestehenden Reihenfolge und Kodierung speichern.
function savedistributor() {
    var newidfile = '';
    for (var n = 0; n < DISTRIBUTLINES; n++) {
        var event = $("#ideventNR"+n).val();
        if (event === undefined || event === null || event === 'undefined') continue;
        newidfile += event.replace(/ /g,'[SP]')+'=>cmd'+$("#ideventCMD"+n).val()+'[SP]ID[SP]'+$("#ideventID"+n).val()+'[NL]';
    }
    return MSwitch_Section_Save('distributor','setbridge '+newidfile,newidfile.replace(/\[NL\]/g,'\n').replace(/\[SP\]/g,' '));
}

function checkdistricode() {

    // Bei Änderungen am Event-Verteiler die Sperrfunktion für weitere Bedienelemente aufrufen.
    globallock = ' unsaved disributor ';
    ["aw_md", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(lock,);
    randomdev.forEach(lock);
    return;
}

// -----------------------------------------------------------------------------
// Hilfe und kontextbezogene Informationen
// -----------------------------------------------------------------------------

function fullhelp() {
    $("#helptext").css("display", "block");

    var text = MSwitch_UI_Text("js_help_enable") + " <input type='button' value='" + MSwitch_UI_TextAttr("js_yes") +
        "' onclick='javascript: aktivatehelp()'><br><br><br>&nbsp;";

    $("#helptext").html(text);
    $('html, body').animate({
        scrollTop: $("#helptext").offset().top - 80
    }, 500);

    return;
}

async function aktivatehelp() {
    const url=new URL(location.pathname,location.href);
    url.searchParams.set('cmd','attr '+devicename+' MSwitch_Help 1');
    url.searchParams.set('XHR','1');
    try{await MSwitch_SaveRequest(url,'help')}catch(e){return}

    var text = "<br><br>" + MSwitch_UI_Text("js_help_enabled") + " <input type='button' value='" + MSwitch_UI_TextAttr("js_reload_page") +
        "' onclick='javascript: reload()'><br><br><br><br>&nbsp;";

    $("#helptext").html(text);
    $('html, body').animate({
        scrollTop: $("#helptext").offset().top - 80
    }, 500);

    return;
}

// >>> RESET_MSWITCH_MODERN_HELP_20261219_1906 BEGIN
// Nur Modern: Original-Hilfetexte als lesbare Abschnitte statt einer Folge von BRs.
// Die Texte werden bei Bedarf ueber den lesenden GET uiHelp abgerufen.
function MSwitch_Modern_HelpEscape(value) {
    // Vorhandene Entities bleiben Text; auch <X>, <NAME> und Vergleiche bleiben lesbar.
    return String(value == null ? '' : value)
        .replace(/&(?!(?:amp|lt|gt|quot|apos|nbsp|#\d+|#x[0-9a-f]+);)/gi, '&amp;')
        .replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function MSwitch_Modern_HelpInline(value) {
    // Nur die in den Sprachdateien verwendeten, attributlosen Format-Tags zulassen.
    // Alle anderen Tags bzw. technischen Platzhalter werden wortwoertlich angezeigt.
    var chunks = String(value).split(/(<\/?(?:strong|u|small|b|i|em)>)/gi);
    var stack = [], out = '';
    chunks.forEach(function (chunk) {
        var tag = chunk.match(/^<(\/?)(strong|u|small|b|i|em)>$/i);
        if (!tag) { out += MSwitch_Modern_HelpEscape(chunk); return; }
        var name = tag[2].toLowerCase();
        if (!tag[1]) { stack.push(name); out += '<' + name + '>'; }
        else if (stack[stack.length - 1] === name) { stack.pop(); out += '</' + name + '>'; }
    });
    while (stack.length) out += '</' + stack.pop() + '>';
    return out;
}

function MSwitch_Modern_HelpMarkup(raw, reference) {
    var lines = String(raw).replace(/<br\s*\/?>/gi,'\n')
        .replace(/<hr\s*\/?>/gi,'\n<hr>\n').split(/\r?\n/);
    var sections = [], blocks = [], paragraph = [], items = [], listType = '', strongBlock = [];
    var inStrong = false;
    function flushParagraph() {
        if (!paragraph.length) return;
        blocks.push('<p>' + paragraph.map(MSwitch_Modern_HelpInline).join('\n') + '</p>');
        paragraph = [];
    }
    function flushList() {
        if (!items.length) return;
        var tag = listType === 'ol' ? 'ol' : 'ul';
        blocks.push('<' + tag + '>' + items.join('') + '</' + tag + '>');
        items = []; listType = '';
    }
    function flushStrong() {
        if (!strongBlock.length) return;
        blocks.push('<pre class="msw-help-code">' + strongBlock.map(MSwitch_Modern_HelpEscape).join('\n') + '</pre>');
        strongBlock = [];
    }
    function flush() { flushParagraph(); flushList(); flushStrong(); }
    function section() {
        flush();
        if (blocks.length) sections.push('<section class="msw-help-section">' + blocks.join('') + '</section>');
        blocks = [];
    }
    lines.forEach(function (line) {
        var s = line.trim();
        if (inStrong) {
            if (/<\/strong>/i.test(s)) {
                var last = s.replace(/<\/strong>/i,'').trim();
                if (last) strongBlock.push(last);
                flushStrong(); inStrong = false;
            } else strongBlock.push(s);
            return;
        }
        if (!s) { flush(); return; }
        if (s === '<hr>') { section(); return; }
        if (/^<strong>\s*<\/strong>$/i.test(s)) return;
        if (/^<strong>$/i.test(s)) { flush(); inStrong = true; return; }
        var heading = s.match(/^<strong>(.+)<\/strong>$/i);
        if (heading) {
            if (reference) section(); else flush();
            blocks.push('<h3>' + MSwitch_Modern_HelpInline(heading[1]) + '</h3>');
            return;
        }
        var bullet = s.match(/^[-•]\s+(.+)$/);
        var numbered = s.match(/^(\d+)\.\s+(.+)$/);
        if (bullet || numbered) {
            flushParagraph();
            var type = numbered ? 'ol' : 'ul';
            if (items.length && type !== listType) flushList();
            listType = type;
            items.push('<li' + (numbered ? ' value="' + Number(numbered[1]) + '"' : '') + '>' +
                MSwitch_Modern_HelpInline(numbered ? numbered[2] : bullet[1]) + '</li>');
            return;
        }
        flushList();
        if (/^(?:Hinweis(?:e)?\b|Achtung\b|Wichtig\b|Note\b|Important\b|Warning\b)/i.test(s)) {
            flushParagraph();
            blocks.push('<p class="msw-help-note">' + MSwitch_Modern_HelpInline(s) + '</p>');
            return;
        }
        if (/^(?:\[[^\]]+\]$|(?:TIME|REPEAT|RANDOM|ID|WDAY|WEEKEND|WEEK|CMONTH|CDAY|DATE|ARG)=|(?:set|attr|get|defmod)\s+|\$[A-Z_]+\s*[=~<>]|(?:Format|Syntax|Beispiel\d*|Example\d*)\s*:\s*\S)/i.test(s)) {
            flushParagraph();
            blocks.push('<pre class="msw-help-code">' + MSwitch_Modern_HelpInline(s) + '</pre>');
            return;
        }
        if (s.length < 90 && /:$/.test(s) && !/[<>]/.test(s)) {
            flushParagraph();
            blocks.push('<h3>' + MSwitch_Modern_HelpInline(s.replace(/:$/, '')) + '</h3>');
            return;
        }
        paragraph.push(s);
    });
    section();
    return sections.join('');
}

function MSwitch_Modern_HelpDialog(root, field, raw) {
    var reference = ['set','get','attr'].indexOf(field) !== -1;
    var topicKey = 'help_topic_' + field;
    var topic = MSwitch_UI_Text(topicKey);
    if (!topic || topic === '[' + topicKey + ']') topic = field;
    var title = MSwitch_UI_Text('js_help') + ' · ' + topic;
    var formatted = raw == null ? '' : MSwitch_Modern_HelpMarkup(raw, reference);
    if (!formatted) formatted = '<section class="msw-help-section"><p>' +
        MSwitch_Modern_HelpEscape(MSwitch_UI_Text('js_help_missing')) + '</p></section>';

    if (!document.getElementById('msw-modern-help-style')) {
        var style = document.createElement('style');
        style.id = 'msw-modern-help-style';
        style.textContent = `
.ui-dialog.msw-modern-help-dialog:has(#msw-modern-help-content) {
    box-sizing:border-box; max-width:calc(100vw - 24px);
    padding:0!important; border:1px solid var(--msw-border)!important;
    border-radius:12px!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important; box-shadow:0 12px 36px rgba(0,0,0,.24);
    font:14px/1.55 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
}
.msw-modern-help-dialog .ui-dialog-titlebar {
    box-sizing:border-box; display:block!important; min-height:44px;
    padding:10px 14px!important; background:var(--msw-soft)!important;
    background-image:none!important; color:var(--msw-accent)!important;
    border:0!important; border-bottom:1px solid var(--msw-border)!important;
    border-radius:11px 11px 0 0!important;
}
.msw-modern-help-dialog .ui-dialog-titlebar .ui-dialog-title {
    display:block!important; color:var(--msw-accent)!important;
    font-weight:650; font-size:16px; white-space:normal; overflow-wrap:anywhere;
}
.msw-modern-help-dialog .ui-dialog-content {
    box-sizing:border-box; padding:12px!important; min-width:0!important;
    max-height:calc(100vh - 136px); max-height:calc(100dvh - 136px);
    overflow:auto!important; overscroll-behavior:contain;
    background:var(--msw-card)!important; color:var(--msw-ink)!important;
}
#msw-modern-help-content, #msw-modern-help-content * {box-sizing:border-box}
#msw-modern-help-content {
    display:grid; gap:9px; width:100%; min-width:0;
    text-align:left; color:var(--msw-ink); white-space:normal;
    font:14px/1.6 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
    overflow-wrap:anywhere;
}
#msw-modern-help-content .msw-help-section {
    min-width:0; margin:0; padding:13px;
    border:1px solid var(--msw-border); border-radius:8px;
    background:var(--msw-bg); color:var(--msw-ink);
    display:flow-root;
}
#msw-modern-help-content .msw-help-section > :first-child {margin-top:0!important}
#msw-modern-help-content .msw-help-section > :last-child {margin-bottom:0!important}
#msw-modern-help-content p {margin:0 0 10px; white-space:pre-line}
#msw-modern-help-content h3 {
    margin:15px 0 7px; color:var(--msw-accent);
    font:650 15px/1.4 system-ui,sans-serif; overflow-wrap:anywhere;
}
#msw-modern-help-content ul, #msw-modern-help-content ol {
    margin:0 0 10px; padding-left:22px; list-style-position:outside;
}
#msw-modern-help-content ul {list-style-type:disc}
#msw-modern-help-content ol {list-style-type:decimal}
#msw-modern-help-content li {margin:0 0 5px}
#msw-modern-help-content .msw-help-code {
    display:block; min-width:0; max-width:100%; margin:0 0 10px; padding:9px 10px;
    background:var(--msw-card); color:var(--msw-ink); border:1px solid var(--msw-border);
    border-radius:5px; font:13px/1.55 ui-monospace,SFMono-Regular,Consolas,monospace;
    white-space:pre-wrap; overflow-wrap:anywhere; word-break:normal; overflow:visible;
}
#msw-modern-help-content .msw-help-note {
    background:var(--msw-soft); padding:9px 11px; border-radius:6px;
    border-inline-start:3px solid var(--msw-accent);
}
#msw-modern-help-content small {font-size:inherit}
.msw-modern-help-dialog .ui-dialog-buttonpane {
    margin:0!important; padding:10px 12px!important; border:0!important;
    border-top:1px solid var(--msw-border)!important; border-radius:0 0 11px 11px;
    background:var(--msw-card)!important;
}
.msw-modern-help-dialog .ui-dialog-buttonpane button {
    min-width:88px; min-height:36px; margin:0!important; padding:8px 18px!important;
    border:1px solid var(--msw-accent)!important; border-radius:6px!important;
    background:var(--msw-accent)!important; background-image:none!important;
    color:var(--msw-bg)!important; font:inherit!important; font-weight:600!important;
}
.msw-modern-help-dialog .ui-dialog-buttonpane button:focus-visible {
    outline:2px solid var(--msw-accent); outline-offset:2px;
}
.ui-widget-overlay.msw-modern-help-overlay {
    background:rgba(0,0,0,.32)!important; background-image:none!important; opacity:1!important;
}
@media (max-width:720px) {
    .msw-modern-help-dialog .ui-dialog-content {padding:9px!important}
    #msw-modern-help-content .msw-help-section {padding:11px}
    .msw-modern-help-dialog .ui-dialog-buttonpane .ui-dialog-buttonset {float:none!important; width:100%}
    .msw-modern-help-dialog .ui-dialog-buttonpane button {width:100%; min-height:44px}
}
`;
        document.head.appendChild(style);
    }
    var previousOverlays = Array.from(document.querySelectorAll('.ui-widget-overlay'));
    FW_okDialog('<div id="msw-modern-help-content">' + formatted + '</div>');
    function decorate() {
        var help = document.getElementById('msw-modern-help-content');
        var dialog = help && help.closest('.ui-dialog');
        var content = help && help.closest('.ui-dialog-content');
        if (!dialog || !content) return false;
        if (typeof dialog.mswHelpCleanup === 'function') dialog.mswHelpCleanup();
        dialog.classList.add('msw-modern-help-dialog');
        var keys = ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'];
        function theme() {
            var palette = window.getComputedStyle(root);
            keys.forEach(function (key) {
                var value = palette.getPropertyValue(key).trim();
                if (value) dialog.style.setProperty(key, value);
            });
        }
        theme();
        var overlays = Array.from(document.querySelectorAll('.ui-widget-overlay')).filter(function (overlay) {
            return previousOverlays.indexOf(overlay) === -1;
        });
        var overlay = overlays.length === 1 ? overlays[0] : null;
        if (overlay) overlay.classList.add('msw-modern-help-overlay');
        var widget = $(content);
        var observer = typeof MutationObserver !== 'undefined' ? new MutationObserver(theme) : null;
        if (observer) observer.observe(root, {attributes:true, attributeFilter:['style']});
        function fit() {
            if (!dialog.isConnected || !dialog.contains(help)) { cleanup(); return; }
            try {
                widget.dialog('option', {
                    title:title,
                    width:Math.max(1, Math.min(reference ? 900 : 720, window.innerWidth - 24)),
                    height:'auto',
                    maxHeight:Math.max(120, window.innerHeight - 24),
                    position:{my:'center', at:'center', of:window, collision:'fit'}
                });
            } catch (e) {
                // Native FHEMWEB-Bedienung und CSS bleiben auch bei aelteren Versionen erhalten.
            }
        }
        function cleanup() {
            window.removeEventListener('resize', fit);
            if (observer) observer.disconnect();
            if (overlay) overlay.classList.remove('msw-modern-help-overlay');
            dialog.classList.remove('msw-modern-help-dialog');
            keys.forEach(function (key) { dialog.style.removeProperty(key); });
            widget.off('dialogclose.mswHelp', cleanup);
            delete dialog.mswHelpCleanup;
        }
        dialog.mswHelpCleanup = cleanup;
        widget.one('dialogclose.mswHelp', cleanup);
        window.addEventListener('resize', fit);
        fit();
        return true;
    }
    if (!decorate()) window.setTimeout(decorate, 0);
}
// <<< RESET_MSWITCH_MODERN_HELP_20261219_1906 END

// Kontext-Hilfe und Config-Service-Attributhilfe ohne Reload anzeigen.
function MSwitch_Help_Open(kind,field) {
    var ticket = ++mswHelpDialogTicket;
    MSwitch_UI_Feedback('msw-help-status',MSwitch_Help_Text('js_help_loading','Loading help…'),'pending',0);
    return MSwitch_Help_Request(kind,field).then(function (raw) {
        if (ticket !== mswHelpDialogTicket) return;
        MSwitch_UI_Feedback('msw-help-status','');
        var root = document.getElementById('msw-modern-root');
        if (root) MSwitch_Modern_HelpDialog(root,field,raw);
        else FW_okDialog('<div>'+MSwitch_Modern_HelpEscape(MSwitch_UI_Text('js_help')+' '+field)+':<br>'+
            (raw === null ? MSwitch_Modern_HelpEscape(MSwitch_UI_Text('js_help_missing')) : MSwitch_Help_Inline(raw))+'</div>');
    }).catch(function () {
        if (ticket === mswHelpDialogTicket)
            MSwitch_UI_Feedback('msw-help-status',MSwitch_Help_Text('js_help_failed','Help could not be loaded. Please try again.'),'error',10000);
    });
}
function hilfe(field) {
    return MSwitch_Help_Open('topic',field);
}
// Der bestehende Config-Service ruft hilfeconfig dynamisch beim Klick auf.
// Die gespeicherte .sysconf und die Config-Datei bleiben unveraendert.
if (typeof CONFIGD !== 'undefined' && CONFIGD === devicename && typeof window.hilfeconfig === 'function')
    window.hilfeconfig = function (field) {return MSwitch_Help_Open('attr',field);};

function MSwitch_Help_VariablesMarkup(texts) {
    var groups = [["date",[["$we / !$we",1],["isday / !isday",2],["$year",3],["$month",4],["$day",5],["$wday",6],["$yday",7],["$hms",8],["$timestamp",9],["$hour / [HOUR]",25],["$min / [MIN]",26],["$sec",27],["$time",28],["[YEAR] / [MONTH] / [DAY] / [YDAY] / [WDAY] / [HMS]",29]]],["device",[["$SELF",10],["$ARG",11],["$EVENT",15],["$EVTFULL",15],["$EVTPART* (1,2,3)",16],["[EV(ENT/TFULL/TPART1,2,3):h*]",17],["$NAME",30],["$ALIAS",31],["MSwitch_Self",32]]],["time",[["[HH:MM-HH:MM]",12],["[HH:MM-HH:MM|1234567]",13],["[!HH:MM-HH:MM]",14]]],["reading",[["[Device:Reading]",18],["[Device:Reading:d]",19],["[ReadingsVal:Device:Reading:Standard]",20],["[ReadingsNum:Device:Reading:Standard]",21],["[ReadingsAge:Device:Reading:Standard]",22],["[AttrVal:Device:Attr:Standard]",23],["[InternalVal:Device:Reading:Standard]",24],["[Device:Reading0::3]",34],["[Device:Reading0::3_time]",35]]],["ops",[["AND / OR / =",33]]]];
    var escapeText = MSwitch_Modern_HelpEscape;
    function value(key) {return Object.prototype.hasOwnProperty.call(texts,key) ? texts[key] : '['+key+']';}
    var html = '';
    groups.forEach(function (group) {
        html += '<div class="msw-vars-group"><div class="msw-vars-heading">' + escapeText(value("js_vars_" + group[0])) + '</div>';
        group[1].forEach(function (entry) {
            html += '<div class="msw-vars-entry"><code>' + escapeText(entry[0]) +
                (entry[1] >= 25 ? ' <small class="msw-vars-ki">Ki</small>' : '') + '</code><div>' +
                escapeText(value("js_var_" + entry[1])) + '</div></div>';
        });
        html += '</div>';
    });
    return html;
}
function MSwitch_Help_LoadVariables(details) {
    if (!details.open || details.dataset.mswHelp === 'pending' || details.dataset.mswHelp === 'loaded') return;
    var target = details.querySelector('.msw-vars-grid');
    if (!target) return;
    details.dataset.mswHelp = 'pending';
    target.textContent = MSwitch_Help_Text('js_help_loading','Loading help…');
    return MSwitch_Help_Request('variables','').then(function (raw) {
        if (raw === null) throw new Error('Missing variable help');
        var texts = JSON.parse(raw);
        if (!texts || typeof texts !== 'object') throw new Error('Invalid variable help');
        target.innerHTML = MSwitch_Help_VariablesMarkup(texts);
        details.dataset.mswHelp = 'loaded';
    }).catch(function () {
        delete details.dataset.mswHelp;
        target.textContent = MSwitch_Help_Text('js_help_failed','Help could not be loaded. Please try again.');
        var retry = document.createElement('button');
        retry.type = 'button';retry.classList.add('msw-modern-control');
        retry.textContent = MSwitch_Help_Text('js_help_retry','Retry');
        retry.addEventListener('click',function () {MSwitch_Help_LoadVariables(details);});
        target.appendChild(retry);
    });
}
document.addEventListener('toggle',function (event) {
    var details = event.target;
    if (details && details.matches && details.matches('details.msw-vars-help')) MSwitch_Help_LoadVariables(details);
},true);

// -----------------------------------------------------------------------------
// Widgets und Befehlsargumente
// -----------------------------------------------------------------------------

// Leert das Argumentfeld und die zugehörige Widget-Ausgabe.
function noarg(target, copytofield) {
    if (debug == 'on') {
        console.debug('noarg')
    };
    document.getElementById(copytofield).value = '';
    document.getElementById(target).innerHTML = '';
    return;
}

// Leert die Felder, wenn keine Aktion ausgewählt ist.
function noaction(target, copytofield) {
    if (debug == 'on') {
        console.debug('noaction')
    };
    document.getElementById(copytofield).value = '';
    document.getElementById(target).innerHTML = '';
    return;
}

// Frontend-Widgets für Gerätebefehle.

function slider(first, step, last, target, copytofield) {
    if (debug == 'on') {
        console.debug('slider')
    };
    var selected = document.getElementById(copytofield).value;
    var selectfield = "<div class='col3'><div class='fhemWidget' cmd='pct' reading='state' dev='webtestdummy' arg='slider,1,10,100' current='farbe test1'></div></div>";
    document.getElementById(target).innerHTML = selectfield + '<br>';
    FW_replaceWidgets();
    return;
}

function textfieldlong(copytofield, target) {
    if (debug == 'on') {
        console.debug('textfield')
    };
    var selected = document.getElementById(copytofield).value;
    var ID = Math.random();
    var ID1 = Math.random();
    var IDFinish = ID1 + ID;
    if (copytofield.indexOf('cmdonopt') != -1) {
        var selectfield = "<input id='" + IDFinish + "' onClick='javascript:bigwindow(this.id);' type='text' size='30' value='" +
            selected + "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\"     onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\"  >";
        document.getElementById(target).innerHTML = selectfield + '<br>';
    } else {
        var selectfield = "<input id='" + IDFinish + "' onClick='javascript:bigwindow(this.id);' type='text' size='30' value='" +
            selected + "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\" onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\">";
        document.getElementById(target).innerHTML = selectfield + '<br>';
    }
    return;
}

function setargument(argument1, argument2) {
    var field = document.getElementById(argument1);
    if (field) field.value = argument2;
}

// Wechselt zwischen Widget und direkter Texteingabe.
function changeinput(argument1, argument3, argument4, argument5) {
    var argument2 = argument1 + "_widget";
    var selected = document.getElementById(argument3).value;
    var myRegEx = new RegExp('\\[|\\$|{|\s');
    treffer = selected.match(myRegEx);
    if (treffer !== null) {
        var sel = "";

        sel = MSwitch_UI_Text("js_widget_error");

        FW_okDialog(sel);
        return;
    }

    var test = document.getElementById(argument1).style.display;
    var test1 = document.getElementById(argument2).style.display;
    var oldval = document.getElementById(argument3).value;
    var tofield = argument3 + "_oldval";

    if (test1 == 'none') {
        activate(document.getElementById(argument5).value, argument1, argument4, argument3)
    } else {
        $("#" + argument2 + "").css("display", "none");
    }

    // Sichtbarkeit des Texteingabefelds umschalten.
    if (test == 'none') {
        document.getElementById(tofield).value = oldval;

        $("#" + argument1 + "").css("display", "table-cell");
    } else {
        $("#" + argument1 + "").css("display", "none");
    }

    return;
}

// Erzeugt das FHEMWEB-Widget für das angegebene Eingabefeld.
function makewidget(copytofield, target, werte) {
    var selected = document.getElementById(copytofield).value;

    retoption1 = "<table border ='0'>";
    retoption1 += "<tr>";
    retoption1 += "<td>";
    retoption1 += "<div class='fhemWidget' type='set " + devicename + " wizardcont1 " + copytofield +
        " ' cmd='' reading='container' dev='' arg='" + werte + "' current='" + selected + "'></div>";
    retoption1 += "</td>";
    retoption1 += "</tr>";
    retoption1 += "</table>";

    document.getElementById(target + "_widget").innerHTML = retoption1 + '';

    $("#" + target + "").css("display", "none");

    var datatarget = target;
    return;
}

function textfield(copytofield, target) {
    if (debug == 'on') {
        console.debug('textfield')
    };
    var selected = document.getElementById(copytofield).value;

    if (copytofield.indexOf('cmdonopt') != -1) {
        var selectfield = "<input id='" + copytofield + "_oldval' type='text' size='30' value='" + selected +
            "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\"     onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\"    >";
        document.getElementById(target).innerHTML = selectfield + '';
    } else {
        var selectfield = "<input id='" + copytofield + "_oldval'  type='text' size='30' value='" + selected +
            "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\" onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\"  >";
        document.getElementById(target).innerHTML = selectfield + '';
    }
    return;
}

function selectfield(args, target, copytofield) {
    if (debug == 'on') {
        console.debug('selectfield')
    };
    var cmdsatz = args.split(",");
    var selectstart = "<select id=\"" + target + "1\" name=\"" + target + "1\" onchange=\"javascript: aktvalue('" +
        copytofield + "',document.getElementById('" + target + "1').value)\">";
    var selectend = '<\select>';
    var option = '<option value="noArg">noArg</option>';
    var i;
    var len = cmdsatz.length;
    var selected = document.getElementById(copytofield).value;
    for (i = 0; i < len; i++) {
        if (selected == cmdsatz[i]) {
            option += '<option selected value="' + cmdsatz[i] + '">' + cmdsatz[i] + '</option>';
        } else {
            option += '<option value="' + cmdsatz[i] + '">' + cmdsatz[i] + '</option>';
        }
    }
    var selectfield = selectstart + option + selectend;
    document.getElementById(target).innerHTML = selectfield + '<br>';
    return;
}

// Wählt die zur Gerätespezifikation passende Eingabemöglichkeit aus.
function activate(state, target, options, copytofield) {
    // Aufruf aus dem Auswahlfeld.
    if (debug == 'on') {
        console.debug('activate')
    };
    debug = 'state: ' + state + '<br>';
    debug += 'target: ' + target + '<br>';
    debug += 'options: ' + options + '<br>';
    debug += 'copytofield: ' + copytofield + '<br>';

    var globaldetails3 = 'undefined';
    var x = document.getElementsByClassName('devdetails2');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        globaldetails3 += document.getElementById(t).value;
    }
    if (globaldetails2 && globaldetails2 != 'start') {
        if (globaldetails3 != globaldetails2) {
            globallock = ' unsaved device actions';
            ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(lock,);
            randomdev.forEach(lock);
        } else {
            ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(unlock,);
            randomdev.forEach(unlock);
        }
    }
    if (state == 'no_action') {
        var but = target + "_but";
        var widget = target + "_widget";

        $("#" + but + "").css("display", "none");
        $("#" + widget + "").css("display", "none");
        return;
    }

    var optionarray = options.split(" ");
    var werte = new Array();
    for (var key in optionarray) {
        var satz = optionarray[key].split(":");
        var wert1 = satz[0];
        wert3 = satz[1];
        satz.shift();
        var wert2 = satz.join(":");
        werte[wert1] = wert2;
    }
    var devicecmd = new Array();
    if (werte[state] == '') {
        werte[state] = 'textField';
    }
    devicecmd = werte[state].split(",");

    if (devicecmd[0] == 'noArg') {
        noarg(target, copytofield);
    } else if (devicecmd[0] == 'no_Action') {
        noaction();
    } else if (devicecmd[0] == 'textfieldLong') {
        textfieldlong(copytofield, target);
    } else {
        textfield(copytofield, target);
    }

    if (webwidget == 1 && state != '[FREECMD]' && devicecmd[0] != "noArg" && devicecmd[0] != "textField") {
        var selected = document.getElementById(copytofield).value;
        var myRegEx = new RegExp('\\[|\\$|{|\s');
        treffer = selected.match(myRegEx);

        if (werte[state] != "noArg" && treffer === null) {
            makewidget(copytofield, target, werte[state]);

            var r = $("head").attr("root");
            if (r)
                FW_root = r;
            FW_replaceWidgets($("html"));

            var but = target + "_but";
            $("#" + but + "").css("display", "");

            var widget = target + "_widget";
            $("#" + widget + "").css("display", "table-cell");
            return;
        } else if (werte[state] != "noArg" && treffer !== null) {
            makewidget(copytofield, target, werte[state]);

            var r = $("head").attr("root");
            if (r)
                FW_root = r;
            FW_replaceWidgets($("html"));

            var but = target + "_but";
            $("#" + but + "").css("display", "");

            $("#" + target + "").css("display", "table-cell");

            var widget = target + "_widget";
            $("#" + widget + "").css("display", "none");
            return;
        }
    }

    var but = target + "_but";
    var widget = target + "_widget";
    $("#" + but + "").css("display", "none");
    $("#" + widget + "").css("display", "none");

    return;
}

// -----------------------------------------------------------------------------
// Befehle testen und Änderungen verwalten
// -----------------------------------------------------------------------------

// Übergibt einen vorbereiteten Testbefehl an MSwitch und zeigt die Antwort an.
function testcmd(field, cmdname, opt, eventfield) {
    if (debug == 'on') {
        console.debug('testcmd')
    };
    comand = $("[name=" + field + "]").val();
    comand = comand.trim();

    if (comand == 'no_action') {
        return;
    }

    if (cmdname != 'FreeCmd') {
        comand1 = $("[name=" + opt + "]").val();
        comand = comand + " " + comand1;
        comand = comand.replace(/ /g, '#[sp]');
        comand = comand + " " + eventfield;
        cmd = 'get ' + devicename + ' extcmd ' + cmdname + ' ' + encodeURIComponent(comand);
        window.MSwitchTransport.command(FW_root + '?cmd=' + cmd + '&XHR=1', function (resp) {
            FW_okDialog(resp);
        });
    } else {
        comand = comand.replace(/ /g, '#[sp]')
        comand = comand.replace(/;/g, '#[se]')
        comand = comand.replace(/\n/g, '#[nl]')
        comand = comand + " " + eventfield;
        cmd = 'get ' + devicename + ' extcmd ' + cmdname + ' ' + encodeURIComponent(comand);
        window.MSwitchTransport.command(FW_root + '?cmd=' + cmd + '&XHR=1', function (resp) {
            FW_okDialog(resp);
        });
    }
    return;
}

// Kennzeichnet nicht gespeicherte Triggerdetails und ruft die Sperrfunktion auf.
function closetrigger() {
    if (debug == 'on') {
        console.debug('closetrigger')
    }
    globallock = ' unsaved trigger details';
    ["aw_dist1", "aw_dist2", "aw_dist", "aw_dev", "aw_det", "aw_trig", "aw_md20", "aw_addevent"].forEach(lock,);
    randomdev.forEach(lock);
}

// Ruft die Entsperrfunktion für die Trigger-Bedienelemente auf.
function opentrigger() {
    if (debug == 'on') {
        console.debug('opentrigger')
    }
    ["aw_dist1", "aw_dist2", "aw_dist", "aw_dev", "aw_det", "aw_trig", "aw_md20", "aw_addevent"].forEach(unlock,);
    randomdev.forEach(unlock);
}

// Lädt die Detailseite des aktuellen MSwitch-Geräts neu.
function reload() {
    if (debug == 'on') {
        console.debug('reload')
    }
    window.location.href = "/fhem?detail=" + devicename;
}

function newname() {
    if (debug == 'on') {
        console.debug('newname')
    }
    newname = document.getElementById('newname').value;
    if (devicename == newname) {
        return;
    }
    if (newname == '') {
        return;
    }
    comand = 'rename' + devicename + newname;

    cmd = comand;

    window.location.href = window.MSwitchTransport.append(location.pathname+'?cmd='+encodeURIComponent('rename '+devicename+' '+newname)+'&detail='+encodeURIComponent(newname));
    return;
}

function rename(device) {
    if (debug == 'on') {
        console.debug('rename')
    }

    newname = document.getElementById('ren2_' + device).value;
    if (devicename == device) {
        return;
    }
    if (newname == '') {
        return;
    }

    conf = device + " " + newname;
    var nm = $(t).attr("nm");
    var def = nm + " change_renamed " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);

    return;
}

// Sperr- und Entsperrfunktionen für Eingabefelder (derzeit durch vorzeitiges return deaktiviert).
function lock(elem, text) {
    return;

    if (debug == 'on') {
        console.debug('lock')
    }
    if (document.getElementById(elem)) {
        document.getElementById(elem).style.backgroundColor = "#ADADAD";
        document.getElementById(elem).disabled = true;
        if (!document.getElementById(elem).model) {
            document.getElementById(elem).model = document.getElementById(elem).value;
        }
        document.getElementById(elem).value = 'N/A' + globallock;
    }
}

function unlock(elem, index) {
    return;
    if (debug == 'on') {
        console.debug('unlock')
    }
    if (document.getElementById(elem)) {
        document.getElementById(elem).style.backgroundColor = "";
        document.getElementById(elem).disabled = false;
        if (document.getElementById(elem).model === undefined) {
            return;
        }
        document.getElementById(elem).value = document.getElementById(elem).model;
    }
}

// Kodiert die Konfiguration für die Übergabe an MSwitch.
function saveconfig(conf) {
    if (debug == 'on') {
        console.debug('saveconfig')
    };
    conf = conf.replace(/\n/g, '#[EOL]'); // !!!
    conf = conf.replace(/:/g, '#c[dp]');
    conf = conf.replace(/;/g, '#c[se]');
    conf = conf.replace(/ /g, '#c[sp]');
    var nm = $(t).attr("nm");
    var def = nm + " saveconfig " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// >>> MSW_MODERN_BIGWINDOW BEGIN: optische Anpassung des nativen FHEM-Dialogs.
// Nur der erweiterte MSwitch-Editor wird markiert; FW_okDialog bleibt unverändert.
function MSwitch_Modern_BigWindow(root, previousOverlays) {
    var textarea = document.getElementById('valtrans');
    var dialog = textarea && textarea.closest('.ui-dialog');
    var content = textarea && textarea.closest('.ui-dialog-content');
    if (!root || !dialog || !content) return false;

    if (!document.getElementById('msw-bigwindow-style')) {
        var style = document.createElement('style');
        style.id = 'msw-bigwindow-style';
        style.textContent = `
.ui-dialog.msw-bigwindow-dialog:has(#valtrans) {
    box-sizing:border-box; max-width:calc(100vw - 24px);
    padding:0!important; border:1px solid var(--msw-border)!important;
    border-radius:12px!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important;
    box-shadow:0 12px 36px rgba(0,0,0,.24);
    font-family:system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
    font-size:14px; line-height:1.45;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-titlebar {
    box-sizing:border-box; min-height:24px;
    border:0!important; border-bottom:1px solid var(--msw-border)!important;
    border-radius:11px 11px 0 0!important; background:var(--msw-soft)!important;
    color:var(--msw-ink)!important;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-content {
    box-sizing:border-box; padding:14px!important;
    max-height:calc(100vh - 112px); max-height:calc(100dvh - 112px);
    overflow:auto!important; min-width:0!important;
    background:var(--msw-card)!important; color:var(--msw-ink)!important;
}
.msw-bigwindow-dialog:has(#valtrans) div:has(> #valtrans) {
    width:100%; min-width:0; white-space:normal!important;
}
.msw-bigwindow-dialog:has(#valtrans) div:has(> #valtrans) > br {display:none}
.msw-bigwindow-dialog #valtrans {
    box-sizing:border-box!important; display:block; width:100%!important;
    max-width:100%; min-width:0; height:clamp(150px,34vh,380px);
    padding:12px; margin:0; resize:vertical;
    border:1px solid var(--msw-border)!important; border-radius:7px;
    background:var(--msw-bg)!important; color:var(--msw-ink)!important;
    font:13px/1.55 ui-monospace,SFMono-Regular,Consolas,monospace;
}
.msw-bigwindow-dialog #valtrans:focus {
    outline:2px solid var(--msw-accent)!important; outline-offset:1px;
    border-color:var(--msw-accent)!important;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-buttonpane {
    margin:0!important; padding:9px 14px!important;
    border:0!important; border-top:1px solid var(--msw-border)!important;
    border-radius:0 0 11px 11px; background:var(--msw-card)!important;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-buttonpane button {
    min-width:80px; min-height:34px; margin:0!important; padding:6px 16px!important;
    border:1px solid var(--msw-accent)!important; border-radius:6px!important;
    background:var(--msw-accent)!important; color:var(--msw-bg)!important;
    font:inherit!important; font-weight:600!important; cursor:pointer;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-buttonpane button:hover {filter:brightness(.92)}
.msw-bigwindow-dialog:has(#valtrans) :is(button,input[type="button"]):focus-visible {
    outline:2px solid var(--msw-accent); outline-offset:2px;
}
.msw-bigwindow-dialog:has(#valtrans) input[type="button"] {
    border:1px solid var(--msw-border)!important; border-radius:5px;
    background:var(--msw-bg)!important; color:var(--msw-accent)!important;
    font:inherit; padding:4px 8px; cursor:pointer;
}
.msw-bigwindow-dialog .msw-vars-help {margin-top:12px;border:1px solid var(--msw-border);border-radius:8px;overflow:hidden;white-space:normal}
.msw-bigwindow-dialog .msw-vars-help summary {padding:12px;cursor:pointer;background:var(--msw-soft);color:var(--msw-accent);font-weight:600}
.msw-bigwindow-dialog .msw-vars-grid {display:grid;grid-template-columns:minmax(0,1fr);gap:8px;padding:8px}
.msw-bigwindow-dialog .msw-vars-group {border:1px solid var(--msw-border);border-radius:6px;min-width:0;overflow:hidden}
.msw-bigwindow-dialog .msw-vars-heading {padding:6px 10px;background:var(--msw-soft);color:var(--msw-accent);font-weight:600}
.msw-bigwindow-dialog .msw-vars-entry {display:grid;grid-template-columns:minmax(0,38%) minmax(0,1fr);gap:10px;padding:5px 10px;overflow-wrap:anywhere;line-height:1.35;color:var(--msw-ink);align-items:start;background:var(--msw-card)}
.msw-bigwindow-dialog .msw-vars-entry:nth-child(even) {background:var(--msw-bg)}
.msw-bigwindow-dialog .msw-vars-entry + .msw-vars-entry {border-top:1px solid var(--msw-border)}
.msw-bigwindow-dialog .msw-vars-entry code {display:block;color:var(--msw-accent);font-weight:600;white-space:normal;overflow-wrap:anywhere}
.msw-bigwindow-dialog .msw-vars-ki {font-weight:normal;opacity:.65;font-size:.75em}
@media(max-width:600px){.msw-bigwindow-dialog .msw-vars-entry {grid-template-columns:minmax(0,1fr);gap:2px}}
.ui-widget-overlay.msw-bigwindow-overlay {
    background:rgba(0,0,0,.32)!important; background-image:none!important; opacity:1!important;
}
@media (max-width:600px) {
    .msw-bigwindow-dialog:has(#valtrans) .ui-dialog-content {padding:10px!important}
    .msw-bigwindow-dialog #valtrans {font-size:16px; padding:9px; height:clamp(130px,35vh,300px)}
}
`;
        document.head.appendChild(style);
    }

    // FHEM legt jQuery-UI-Dialog und Overlay ausserhalb von #msw-modern-root an.
    // Deshalb gezielt nur diesen Dialog mit den ermittelten Theme-Variablen versorgen.
    if (typeof dialog.mswBigWindowCleanup === 'function') dialog.mswBigWindowCleanup();
    dialog.classList.add('msw-bigwindow-dialog');
    var keys = ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'];
    function theme() {
        var palette = window.getComputedStyle(root);
        keys.forEach(function (key) {
            var value = palette.getPropertyValue(key).trim();
            if (value) dialog.style.setProperty(key, value);
        });
    }
    theme();
    var observer = typeof MutationObserver !== 'undefined' ? new MutationObserver(theme) : null;
    if (observer) observer.observe(root, {attributes:true, attributeFilter:['style']});

    // Nur das durch diesen Aufruf neu hinzugekommene modale Overlay gestalten.
    var overlays = Array.from(document.querySelectorAll('.ui-widget-overlay')).filter(function (overlay) {
        return previousOverlays.indexOf(overlay) === -1;
    });
    var overlay = overlays.length === 1 ? overlays[0] : null;
    if (overlay) overlay.classList.add('msw-bigwindow-overlay');

    // Native jQuery-UI-Positionierung und Bedienung (OK, ESC, Drag) beibehalten.
    var widget = $(content);
    function fit() {
        if (!dialog.isConnected || !dialog.contains(textarea)) {
            cleanup();
            return;
        }
        try {
            widget.dialog('option', {
                width:Math.max(1, Math.min(1320, window.innerWidth - 24)),
                position:{my:'center', at:'center', of:window, collision:'fit'}
            });
        } catch (e) {
            // Ältere FHEMWEB-Varianten: CSS bleibt wirksam, Dialogfunktion unberührt.
        }
    }
    function cleanup() {
        window.removeEventListener('resize', fit);
        if (observer) observer.disconnect();
        if (overlay) overlay.classList.remove('msw-bigwindow-overlay');
        dialog.classList.remove('msw-bigwindow-dialog');
        keys.forEach(function (key) { dialog.style.removeProperty(key); });
        widget.off('dialogclose.mswBigWindow', cleanup);
        delete dialog.mswBigWindowCleanup;
    }
    dialog.mswBigWindowCleanup = cleanup;
    widget.one('dialogclose.mswBigWindow', cleanup);
    window.addEventListener('resize', fit);
    fit();
    return true;
}
// <<< MSW_MODERN_BIGWINDOW END

// Erweiterter Eingabedialog für Schaltbedingungen.

// Öffnet den erweiterten Eingabedialog.
function bigwindow(targetid, fromsc, type) {
    if (debug == 'on') {
        console.debug('bigwindow')
    };

    if (typeof fromsc == 'undefined') {
        fromsc = "noweb";
    }

    if (typeof type == 'undefined') {
        type = 0;
    }

    targetval = document.getElementById(targetid).value;
    targetval = targetval.replace(/\u2424/g, '\n');
    sel = '<div style="white-space:nowrap;"><br>';
    sel = sel + '<textarea id="valtrans" cols="130" name="TextArea1" rows="10" onChange="bigwindowformat(\'' + targetid +
        '\',\'' + fromsc + '\')">' + targetval + '</textarea>';
    sel = sel + '</div>';

    if (type === 1) {
        sel = sel + varinf;
    }

    // Die klassische Ansicht und alle anderen FHEM-Dialoge bleiben unveraendert.
    var modernRoot = document.getElementById('msw-modern-root');
    var modernEditor = modernRoot && modernRoot.contains(document.getElementById(targetid));
    var previousOverlays = modernEditor ? Array.from(document.querySelectorAll('.ui-widget-overlay')) : [];
    FW_okDialog(sel, '');
    if (modernEditor && !MSwitch_Modern_BigWindow(modernRoot, previousOverlays)) {
        // Falls FHEMWEB den Dialog erst im naechsten Task anlegt.
        window.setTimeout(function () { MSwitch_Modern_BigWindow(modernRoot, previousOverlays); }, 0);
    }
}

// Überträgt den Inhalt des erweiterten Eingabedialogs zurück in das Zielfeld.
function bigwindowformat(targetid, fromsc) {
    if (debug == 'on') {
        console.debug('bigwindowformat')
    };
    var value = document.getElementById('valtrans').value

    if (fromsc == "web") {
        value = value.replace(/\n/g, '\u2424');
    }
    document.getElementById(targetid).value = value;
}

// Eine Gerätegruppe anzeigen.
function showgroup(group) {
    cmd = 'set ' + devicename + ' showgroup ' + group;
    window.MSwitchTransport.command(FW_root + '?cmd=' + encodeURIComponent(cmd) + '&XHR=1');
    return;
}

// Ausgewählte Logeinträge löschen.
function deletelog() {
    if (debug == 'on') {
        console.debug('deletelog')
    };
    anzahl = document.getElementById('dellog').value;
    arg = '';
    for (i = 1; i < anzahl; i++) {
        test = document.getElementById('Checkbox-' + i).checked;
        if (document.getElementById('Checkbox-' + i).checked) {
            arg = arg + i + ',';
        }
    }
    conf = arg;
    var nm = $(t).attr("nm");
    var def = nm + " deletesinglelog " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
    return;
}

// MSwitch-Gerät zurücksetzen.
function reset(option) {
    if (debug == 'on') {
        console.debug('reset')
    };
    var nm = $(t).attr("nm");

    if (option == "check") {
        var def = nm + " reset_device";
    } else {
        var def = nm + " reset_device checked";
    }
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
    return;
}

// -----------------------------------------------------------------------------
// Geräte auswählen, suchen und verwalten
// -----------------------------------------------------------------------------

// Ausgewählte Geräte übernehmen.
function selectdevices() {
    var ausw = document.getElementById('affected_second_devices');
    for (i = 0; i < ausw.options.length; i++) {
        var pos = ausw.options[i];
        if (pos.selected) {
            if (ALLDEVICESSELECTED.includes(pos.value)) {
                continue;
            }

            ALLDEVICESSELECTED.unshift(pos.value);
        }

        // Auf Dubletten prüfen.
        const filteredArray = ALLDEVICESSELECTED
        var selectElement = document.getElementById('affected_third_devices');
        for (var key in filteredArray) {

            //alert(key);
            if (filteredArray[key] != "") {
                var option = new Option(filteredArray[key], filteredArray[key]);
                selectElement.options[key] = option;
            }
        }
    }
    return;
}

// Geräte aus der Auswahl entfernen.
function deletedevices() {
    var NEWLIST = [];
    var ausw = document.getElementById('affected_third_devices');
    for (i = 0; i < ausw.options.length; i++) {
        var pos = ausw.options[i];
        if (pos.selected) {
            continue;
        }
        NEWLIST.unshift(pos.value);
    }

    var select = document.getElementById("affected_third_devices");
    var length = select.options.length;
    for (i = length - 1; i >= 0; i--) {
        select.options[i] = null;
    }

    var selectElement = document.getElementById('affected_third_devices');
    for (var key in NEWLIST) {
        var option = new Option(NEWLIST[key], NEWLIST[key]);
        selectElement.options[key] = option;
    }
    ALLDEVICESSELECTED = NEWLIST;
    var length = select.options.length;
    if (length < 1) {
        $(affected_third_devices).css("width", "175px");
    } else {
        $(affected_third_devices).css("width", "");
    }
    return;
}

// Filtert die Geräteauswahl.
function searchdevice() {
    var value = document.getElementById('searchstring').value;
    var akttype = document.getElementById('modtype').value;
    var regex = new RegExp(value, 'gi');
    var NEWLIST = [];
    var NEWLISTALIAS = [];
    var NEWLISTTYPES = [];
    for (var key in ALLDEVICES) {
        var testdevice = ALLDEVICES[key] + "(a:" + ALLDEVICESALIAS[key] + ")";
        treffer = testdevice.match(regex);

        if (treffer === null) {} else {
            if (akttype == ".*" || akttype == ALLDEVICESTYPE[key]) {
                NEWLIST.push(ALLDEVICES[key]);
                NEWLISTALIAS.push(ALLDEVICESALIAS[key]);
                NEWLISTTYPES.push(ALLDEVICESTYPE[key]);
            }
        }
    }

    var select = document.getElementById("affected_second_devices");
    var length = select.options.length;

    for (i = length - 1; i >= 0; i--) {
        select.options[i] = null;
    }

    var selectElement = document.getElementById('affected_second_devices');

    if (value == "" && akttype == ".*") {
        NEWLIST = ALLDEVICES;
        NEWLISTALIAS = ALLDEVICESALIAS;
    }

    for (var key in NEWLIST) {
        if (NEWLIST[key] == "") {
            continue;
        }
        var option = new Option(NEWLIST[key], NEWLIST[key]);
        var option = new Option(NEWLIST[key] + " (a:" + NEWLISTALIAS[key] + ")", NEWLIST[key]);
        selectElement.options[key] = option;
    }
    return;
}

// Filtert die Liste der möglichen Triggergeräte.
function searchtriggerdevice() {
    var value = document.getElementById('searchstringtrigger').value;
    var selectElement = document.getElementById('trigdevnew');
    var regex = new RegExp(value, 'gi');
    var NEWLIST = [];
    var NEWLISTALIAS = [];

    for (var key in ALLDEVICESTOTRIGGERZUSATZ) {
        var testdevice = ALLDEVICESTOTRIGGERZUSATZ[key];
        treffer = testdevice.match(regex);

        if (treffer === null) {} else {
            NEWLISTALIAS.push(ALLDEVICESTOTRIGGERZUSATZ[key]);
            NEWLIST.push(ALLDEVICESTOTRIGGER[key]);
        }
    }

    var length = selectElement.options.length;

    for (i = length - 1; i >= 0; i--) {
        selectElement.options[i] = null;
    }

    for (var key in NEWLIST) {
        if (NEWLIST[key] == "") {
            continue;
        }
        var option = new Option(NEWLISTALIAS[key], NEWLIST[key]);
        selectElement.options[key] = option;

        if (NEWLIST[key] == DEVICETOTRIGGERSELECT) {
            selectElement.options[key].selected = true;
        }
    }

    if (NEWLIST.length < 10) {
        selectElement.size = NEWLIST.length;
    } else {
        selectElement.size = "1";
    }
}

// Ausgewählte Events aus dem Monitor in das Eingabefeld übertragen.

// Überträgt die Auswahl aus dem Eventmonitor in das Event-Eingabefeld.
function transferevent() {
    if (debug == 'on') {
        console.debug('transferevent')
    };
    var values = $('#lf').val();
    if (values) {
        var string = values.join(',');
        document.getElementById('add_event').value = string;
    }
}

// Sortierreihenfolge aendern, ohne Seitennavigation oder Austausch der Zweige.
// Die serverseitige Sortierung bleibt massgeblich; lokale Eingaben bleiben im DOM.
function MSwitch_Sort_Reorder(rows, order) {
    var byKey = new Map(), parent = rows.length ? rows[0].parentNode : null;
    rows.forEach(function (row) {
        var base = row.querySelector('input[id$="-SAVE"]');
        if (!base || row.parentNode !== parent || byKey.has(base.id.slice(0,-5)))
            throw new Error('Invalid branch list');
        byKey.set(base.id.slice(0,-5),row);
    });
    if (order.length !== rows.length || new Set(order).size !== order.length ||
        order.some(function (key) { return !byKey.has(key); }))
        throw new Error('Branch order mismatch');
    if (!parent || order.every(function (key,index) {return byKey.get(key) === rows[index];})) return;
    // Originale Knoten verschieben: keine Neuanlage, keine Initialisierung,
    // keine Aenderung von Werten, Dirty-Baselines oder laufenden Monitoren.
    var anchor = rows[rows.length-1].nextSibling;
    order.forEach(function (key) { parent.insertBefore(byKey.get(key),anchor); });
}
function changesort(select) {
    select = select || document.getElementById('sort');
    if (!select) return;
    var saved = select.dataset.mswSavedSort;
    if (typeof saved === 'undefined') {
        var initial = Array.from(select.options).find(function (option) {return option.defaultSelected;});
        saved = initial ? initial.value : select.options[0].value;
        select.dataset.mswSavedSort = saved;
    }
    var mode = select.value;
    if (MSwitch_Section_Conflict()) {
        select.value = saved;
        MSwitch_Section_Wait();
        return;
    }
    function feedback(key,fallback,tone,timeout) {
        MSwitch_UI_Feedback('msw-sort-status',MSwitch_Trigger_Text(key,fallback),tone,timeout);
    }
    mswSectionBusy = true;
    select.disabled = true;
    select.setAttribute('aria-busy','true');
    feedback('js_sort_pending','Sorting command branches…','pending',0);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' sort_device '+mode+' ajax');
    url.searchParams.set('XHR','1');
    var confirmed = false;
    return MSwitch_SaveRequest(url,'sort').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        var result = JSON.parse(response);
        if (!result || result.device !== devicename || result.mode !== mode || typeof result.order !== 'string')
            throw new Error('Sort not confirmed');
        confirmed = true;
        select.dataset.mswSavedSort = mode;
        select.value = mode;
        var rows = Array.from(document.querySelectorAll('div[t="1"][idnumber]')).filter(function (row) {
            return row.getAttribute('nm') === devicename;
        });
        MSwitch_Sort_Reorder(rows,result.order ? result.order.split(',') : []);
        feedback('js_sort_success','Command branches sorted.','success',3500);
    }).catch(function (error) {
        if (!confirmed) select.value = saved;
        if (!confirmed && MSwitch_Diag_ShowBlocked(error,'msw-sort-status')) return;
        if (confirmed) feedback('js_sort_mismatch','Sort saved, but displayed branches do not match the server.','error',12000);
        else feedback('js_sort_failed','Sorting could not be confirmed. Please retry.','error',10000);
    }).finally(function () {
        select.disabled = false;
        select.removeAttribute('aria-busy');
        mswSectionBusy = false;
    });
}

// Gerät zu MSwitch hinzufügen.
function addevice(device) {
    if (debug == 'on') {
        console.debug('adddevice')
    };
    var nm = $(t).attr("nm");
    var def = nm + " add_device " + device;
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Gerät aus MSwitch entfernen.
function deletedevice(device) {
    if (debug == 'on') {
        console.debug('deletedevice')
    };
    var nm = $(t).attr("nm");
    var def = nm + " del_device " + device;
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Ausgewählten Befehlswert in das Zielfeld übernehmen.
function aktvalue(target, cmd) {
    if (debug == 'on') {
        console.debug('aktvalue')
    };
    document.getElementById(target).value = cmd;
    return;
}

// Sequenzdaten über Writesequenz an MSwitch übergeben.
function writeattr() {
    if (debug == 'on') {
        console.debug('writeattr')
    };
    conf = '';
    var nm = $(t).attr("nm");
    var def = nm + " Writesequenz " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Loganzeige und gespeichertes Log leeren.
function clearlog() {
    if (debug == 'on') {
        console.debug('clearlog')
    };

    clearlogwindow()
    window.MSwitchTransport.command(FW_root + '?cmd=set ' + devicename + ' clearlog &XHR=1');
    return;
}

// Nur das angezeigte Logfenster leeren.
function clearlogwindow() {
    if (debug == 'on') {
        console.debug('clearlogwindow')
    };
    const area = document.querySelector('textarea[id="log"][name="log"]');
    if(area)MSwitch_logBuffer(area).clear();
    return;
}
// Systemkonfiguration an MSwitch übermitteln.

function savesys(conf) {
    if (debug == 'on') {
        console.debug('savesys')
    };

    /* conf = conf.replace(/:/g,'#[dp]');
    conf = conf.replace(/;/g,'#[se]');
    conf = conf.replace(/ /g,'#[sp]');
    conf = conf.replace(/'/g,'#[st]');
    conf = conf.replace(/\t/g,'#[tab]');
     */

    conf = conf.replace(/&nbsp;/g, '&#160')

    //alert(conf);

    //return;
    conf = str2hex(conf);

    //

    var nm = $(t).attr("nm");
    var def = nm + " savesys " + encodeURIComponent(conf);

    var def = nm + " savesys " + conf;

    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Widget-Wert in die zugehörigen Eingabefelder übernehmen.
function showValue(newValue, copytofield, target) {
    if (debug == 'on') {
        console.debug('showValue')
    };
    var opt = target + '_opt';
    document.getElementById(opt).value = newValue;
    document.getElementById(copytofield).value = newValue;
}

// Wert eines Cookies auslesen.

function getCookieValue(a) {
    const b = document.cookie.match('(^|;)\\s*' + a + '\\s*=\\s*([^;]+)');
    return b ? b.pop() : '';
}

function showtextfield(newValue, copytofield, target) {
    if (debug == 'on') {
        console.debug('showtextfield')
    };
    //alert("showtextfield");
    document.getElementById(copytofield).value = newValue;
}

// Event zur Prüfung an MSwitch übergeben.
function checkevent(event) {
    if (debug == 'on') {
        console.debug('checkevent')
    };
    event = event.replace(/ /g, '~');
    cmd = 'get ' + devicename + ' checkevent ' + event;
    window.MSwitchTransport.command(FW_root + '?cmd=' + encodeURIComponent(cmd) + '&XHR=1');
}

// Übergibt eine Bedingung zur Prüfung an MSwitch.
function checkcondition(condition, event) {
    if (debug == 'on') {
        console.debug('checkcondition')
    }
    var selected = document.getElementById(condition).value;
    if (selected == '') {
        var textfinal = "<div style ='font-size: medium;'>" + NOCONDITION + "</div>";
        FW_okDialog(textfinal);
        return;
    }

    //selected = selected.replace(/\./g,'#[pt]'); // !!!
    //selected = selected.replace(/:/g,'#[dp]');
    //selected= selected.replace(/~/g,'#[ti]');
    //event = event.replace(/~/g,'#[ti]');

    selected = selected.replace(/\|/g, '(DAYS)'); // !!!
    selected = selected.replace(/ /g, '#[sp]');
    event = event.replace(/ /g, '#[sp]');

    transfer = selected + '|' + event;
    transfer = str2hex(transfer);

    cmd = 'get ' + devicename + ' checkcondition ' + transfer;

    window.MSwitchTransport.command(FW_root + '?cmd=' + cmd + '&XHR=1', function (resp) {
        FW_okDialog(resp);
    });
}

$(document).on('click', '#trigon', function () {
    trigon = $("[name=trigon]").val();
    $("#add_event").val(trigon);
    return;
});

$(document).on('click', '#trigoff', function () {
    trigoff = $("[name=trigoff]").val();
    $("#add_event").val(trigoff);
    return;
});

$(document).on('click', '#trigcmdoff', function () {
    trigcmdoff = $("[name=trigcmdoff]").val();
    $("#add_event").val(trigcmdoff);
    return;
});

$(document).on('click', '#trigcmdon', function () {
    trigcmdon = $("[name=trigcmdon]").val();
    $("#add_event").val(trigcmdon);
    return;
});
// Eventmonitor ein- und ausschalten.

$(document).on('change', '#eventmonitor', function () {
    MSwitch_EventMonitor_Set(this);
});

// Live-Logging ein- und ausschalten.

$("#activelog").click(function () {
    var checka = $("[name=activelogging]").prop("checked") ? "1" : "0";
    var arg = "set eventtest logging";
    const url=new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' logging '+checka);
    url.searchParams.set('XHR','1');
    this.disabled=true;
    MSwitch_SaveRequest(url,'logging').catch(()=>{this.checked=checka!=='1'}).finally(()=>{this.disabled=false});
    return;
});

// Klick-Ereignisse der MSwitch-Bedienelemente.
// Trigger-Ereignisse bearbeiten (#aw_md).
$(document).on('click', '#aw_md', function (event) {
    event.preventDefault();
    var values = ['trigon','trigoff','trigcmdon','trigcmdoff'].map(function (name) {
        return String($('[name='+name+']').val() || 'no_trigger');
    });
    if (values[2] === values[0] && values[0] !== 'no_trigger') { FW_okDialog(MSwitch_UI_Text('js_trigger_on')); return; }
    if (values[3] === values[1] && values[1] !== 'no_trigger') { FW_okDialog(MSwitch_UI_Text('js_trigger_off')); return; }
    if (values[0] === values[1] && values[0] !== 'no_trigger') { FW_okDialog(MSwitch_UI_Text('js_trigger_same')); return; }
    var e = values.map(function (v) { return v.replace(/ /g,'~'); });
    return MSwitch_Section_Save('trigger-3','trigger '+e[0]+' '+e[1]+' nosave '+e[2]+' '+e[3],
        e.map(function (v) { return v.replace(/~/g,' '); }));
});

// Permanente Eventspeicherung: Checkbox und Warnung spiegeln ausschliesslich .Trigger_log.
// Vorhandener setreading-Befehl, danach serverseitigen Zustand aus der Detailansicht pruefen.
// Kein Reload, keine Aenderung an Eventliste, Live-Monitor oder anderen Readings.
var mswEventSaveBusy = false;
function MSwitch_EventSave_State(container) {
    var header = container.getElementById('msw-header-eventsave');
    var checkbox = container.getElementById('eventsave');
    var field = header || checkbox;
    var state = field && field.dataset.mswEventsave;
    return state === 'on' || state === 'off' ? state : null;
}
function MSwitch_EventSave_Sync(state) {
    if (state !== 'on' && state !== 'off') return;
    var checkbox = document.getElementById('eventsave');
    var header = document.getElementById('msw-header-eventsave');
    if (checkbox) { checkbox.checked = state === 'on'; checkbox.dataset.mswEventsave = state; }
    if (header) { header.hidden = state !== 'on'; header.dataset.mswEventsave = state; }
}
// Rueckmeldungen als schwebende, zeitlich begrenzte Hinweise ausgeben.
// Weder Kopfzeile noch Event-Zeile aendern dabei ihre Groesse.
function MSwitch_UI_Feedback(id, message, tone, timeout) {
    var item = document.getElementById(id);
    if (!message) {
        if (item) {
            clearTimeout(item.mswHideTimer);
            item.hidden = true;
            item.textContent = '';
        }
        return;
    }
    var stack = document.getElementById('msw-feedback-stack');
    if (!stack) {
        stack = document.createElement('div');
        stack.id = 'msw-feedback-stack';
        stack.className = 'msw-feedback-stack';
        // Auch die klassische Ansicht hat kein modernes Stylesheet.
        stack.style.cssText = 'position:fixed;right:16px;bottom:16px;z-index:10001;display:flex;flex-direction:column;align-items:flex-end;gap:8px;max-width:calc(100vw - 32px);pointer-events:none';
        var root = document.getElementById('msw-modern-root');
        if (root) {
            var theme = getComputedStyle(root);
            stack.style.setProperty('--msw-feedback-bg',theme.getPropertyValue('--msw-card').trim());
            stack.style.setProperty('--msw-feedback-ink',theme.getPropertyValue('--msw-ink').trim());
        }
        document.body.appendChild(stack);
    }
    if (!item) {
        item = document.createElement('span');
        item.id = id;
    }
    if (item.parentNode !== stack) stack.appendChild(item);
    item.className = 'msw-feedback-toast';
    item.style.cssText = 'box-sizing:border-box;max-width:min(360px,100%);padding:10px 14px;border:1px solid #b8b8b8;border-left:4px solid #777;border-radius:7px;box-shadow:0 3px 14px #0003;background:var(--msw-feedback-bg,#fff);color:var(--msw-feedback-ink,#333);font:inherit;font-size:13px;line-height:1.4;overflow-wrap:anywhere;white-space:normal';
    item.style.borderLeftColor = tone === 'success' ? '#26834a' : tone === 'error' ? '#c43d3d' : tone === 'warning' ? '#b98525' : '#777';
    item.setAttribute('role','status');
    item.setAttribute('aria-live',tone === 'error' ? 'assertive' : 'polite');
    item.dataset.tone = tone;
    clearTimeout(item.mswHideTimer);
    item.hidden = false;
    item.textContent = message;
    if (timeout) item.mswHideTimer = setTimeout(function () { item.hidden = true; },timeout);
}
// Level-8-Sperre: nur die eindeutige Serverantwort als erwartete Ablehnung anzeigen.
function MSwitch_Diag_BlockText(value) {
    var response = String(value && value.message ? value.message : value || '').trim();
    if (response === 'MSwitch: Konfiguration waehrend der Laufzeitbeobachtung gesperrt.')
        return MSwitch_Trigger_Text('js_diag_blocked_observe','Not saved: Level 8 diagnostics is running. Configuration is locked until the test ends.');
    if (response === 'MSwitch: Diagnose laeuft; Konfiguration und Benutzerzugriff voruebergehend gesperrt.')
        return MSwitch_Trigger_Text('js_diag_blocked_prepare','Not saved: Level 8 diagnostics is checking the configuration. Please wait until the test ends.');
    return '';
}
function MSwitch_Diag_CheckBlocked(response) {
    if (MSwitch_Diag_BlockText(response)) throw new Error(String(response).trim());
}
function MSwitch_Diag_ShowBlocked(error, id) {
    var text = MSwitch_Diag_BlockText(error);
    if (!text) return false;
    MSwitch_UI_Feedback(id,text,'warning',14000);
    return true;
}
function MSwitch_EventSave_Status(key, fallback, error) {
    MSwitch_UI_Feedback('msw-eventsave-status',key ? MSwitch_Trigger_Text(key,fallback) : '',
        error ? 'error' : 'pending',error ? 9000 : 0);
}
function MSwitch_EventSave_Change(wanted) {
    if (mswSectionBusy || mswSectionPending) { MSwitch_EventSave_Sync(MSwitch_EventSave_State(document)); MSwitch_Section_Wait(); return; }
    var previous = MSwitch_EventSave_State(document);
    var checkbox = document.getElementById('eventsave');
    var header = document.getElementById('msw-header-eventsave');
    if (!previous || mswEventSaveBusy || (checkbox && checkbox.disabled) || wanted === previous) {
        if (previous) MSwitch_EventSave_Sync(previous);
        return;
    }
    if (mswTriggerBusy || mswTriggerPendingRefresh) {
        MSwitch_EventSave_Sync(previous);
        MSwitch_EventSave_Status('js_eventsave_wait','Please wait for the trigger settings to finish.',true);
        return;
    }
    // Bis zur Bestaetigung den zuletzt bekannten Zustand beibehalten, insbesondere beim Abschalten.
    MSwitch_EventSave_Sync(previous);
    MSwitch_LiveEventInvalidate();
    mswEventSaveBusy = true;
    if (checkbox) checkbox.disabled = true;
    if (header) { header.disabled = true; header.setAttribute('aria-busy','true'); }
    MSwitch_EventSave_Status('js_eventsave_pending','Saving event storage setting…',false);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','setreading '+devicename+' .Trigger_log '+wanted);
    url.searchParams.set('XHR','1');
    return MSwitch_SaveRequest(url,'storage',doc=>doc.getElementById('MSwitchWebTR')?.getAttribute('nm')===devicename&&MSwitch_EventSave_State(doc)===wanted).then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== '') throw new Error('Unexpected command response');
        var detailURL = new URL(location.pathname,location.href);
        detailURL.searchParams.set('detail',devicename);
        return window.MSwitchTransport.request(detailURL.href,{credentials:'same-origin',cache:'no-store'});
    }).then(function (response) {
        if (!response.ok) throw new Error('HTTP '+response.status);
        return response.text();
    }).then(function (html) {
        var fresh = new DOMParser().parseFromString(html,'text/html');
        var root = fresh.getElementById('msw-modern-root');
        var eventForm = fresh.getElementById('MSwitchWebTR');
        if ((!root || root.getAttribute('data-msw-device') !== devicename) &&
            (!eventForm || eventForm.getAttribute('nm') !== devicename)) throw new Error('MSwitch detail missing');
        var actual = MSwitch_EventSave_State(fresh);
        if (actual !== wanted) throw new Error('Setting not confirmed');
        MSwitch_EventSave_Sync(actual);
        if (actual === 'on') MSwitch_LiveEventSchedule();
        MSwitch_EventSave_Status(null,'',false);
    }).catch(function (error) {
        MSwitch_EventSave_Sync(previous);
        if (MSwitch_Diag_ShowBlocked(error,'msw-eventsave-status')) return;
        MSwitch_EventSave_Status('js_eventsave_failed','Event storage setting could not be confirmed. Please check or retry.',true);
    }).finally(function () {
        mswEventSaveBusy = false;
        if (checkbox) checkbox.disabled = false;
        if (header) { header.disabled = false; header.removeAttribute('aria-busy'); }
    });
}
$(document).on('change', '#eventsave', function () {
    MSwitch_EventSave_Change(this.checked ? 'on' : 'off');
});
$(document).on('click', '#msw-header-eventsave', function (event) {
    event.preventDefault();
    MSwitch_EventSave_Change('off');
});

// Textfeldhöhe über die vorhandene Größenangabe anpassen.
$(document).on('click', '#aw_little', function () {
    if (debug == 'on') {
        console.debug('#aw_little')
    };
    var sel = document.getElementById('textfie').innerHTML;
    var show = document.getElementById('textfie2');
    var2 = "size=\"6\"";
    var result = sel.replace(/size=\"15\"/g, var2);
    document.getElementById('textfie').innerHTML = result;
});

// Gespeicherte Events asynchron loeschen. Live-Monitor, Pause, Auswahl und offene Kacheln bleiben erhalten.
// Die vorhandene Set-Routine erstellt weiterhin Undo und aendert keine Datenstruktur.
$(document).on('click', '#aw_md20', async function (event) {
    event.preventDefault();
    var button = this;
    if (button.disabled || button.dataset.mswBusy === '1') return;
    if (mswSectionBusy || mswSectionPending) { MSwitch_Section_Wait(); return; }
    if (mswEventAddBusy || mswEventAddPendingRefresh) { MSwitch_EventAdd_Wait(); return; }
    if (!(await MSwitch_Dialog.ask(MSwitch_Trigger_Text('js_eventdelete_confirm','Delete the saved event list?'),{titleKey:'dialog_delete_events',actionKey:'dialog_delete',tone:'danger'}))) return;
    if (!button.isConnected || button.disabled || button.dataset.mswBusy === '1' || mswSectionBusy || mswSectionPending || mswEventAddBusy || mswEventAddPendingRefresh) return;
    function result(key, fallback, color) {
        var tone = color === '#26834a' ? 'success' : color === '#c43d3d' ? 'error' : color ? 'warning' : 'pending';
        MSwitch_UI_Feedback('msw-event-delete-status',MSwitch_Trigger_Text(key,fallback),
            tone,tone === 'success' ? 3500 : tone === 'pending' ? 0 : 9000);
    }
    button.dataset.mswBusy = '1';
    button.disabled = true;
    button.setAttribute('aria-busy','true');
    MSwitch_LiveEventInvalidate();
    result('js_eventdelete_pending','Deleting saved events…');
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' del_trigger ajax');
    url.searchParams.set('XHR','1');
    MSwitch_SaveRequest(url,'clear').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== 'MSW_EVENT_CLEAR_OK') throw new Error('Missing confirmation');
        // Nur gespeicherte Event-Auswahloptionen und Undo-Anzeige nachladen.
        // Keine Ersetzung von Panels oder Monitor-DOM; nicht gespeicherte Auswahl beibehalten.
        var detailURL = new URL(location.pathname,location.href);
        detailURL.searchParams.set('detail',devicename);
        return window.MSwitchTransport.request(detailURL.href,{credentials:'same-origin',cache:'no-store'}).then(function (response) {
            if (!response.ok) throw new Error('HTTP '+response.status);
            return response.text();
        }).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html');
            var source = fresh.getElementById('MSwitchWebTR');
            if (!source || source.getAttribute('nm') !== devicename) throw new Error('MSwitch detail missing');
            var selector = 'select#trigon,select#trigoff,select#trigcmdon,select#trigcmdoff,select#eventtest,select[id^="ideventNR"],select[id^="checkon"],select[id^="checkoff"]';
            document.querySelectorAll(selector).forEach(function (field) {
                var next = fresh.getElementById(field.id);
                if (!next && field.id.indexOf('ideventNR') === 0) next = fresh.getElementById('ideventNR');
                if (!next || next.tagName !== 'SELECT') return;
                var selected = field.value;
                var previous = field.options[field.selectedIndex];
                var options = Array.from(next.options).map(function (option) { return document.importNode(option,true); });
                var preserve = /^(trigon|trigoff|trigcmdon|trigcmdoff|ideventNR)/.test(field.id);
                if (preserve && previous && !options.some(function (option) { return option.value === selected; })) {
                    options.unshift(document.importNode(previous,true));
                }
                field.replaceChildren.apply(field,options);
                if (options.some(function (option) { return option.value === selected; })) field.value = selected;
            });
            window.MSwitch_UndoReplace(document.getElementById('msw-modern-root'),fresh);
            result('js_eventdelete_success','Saved event list deleted.','#26834a');
        }).catch(function () {
            result('js_eventdelete_refresh_failed','Saved events deleted; event choices could not be refreshed.','#b36b00');
        });
    }).catch(function (error) {
        if (MSwitch_Diag_ShowBlocked(error,'msw-event-delete-status')) return;
        result('js_eventdelete_failed','Deletion could not be confirmed. Check before retrying.','#c43d3d');
    }).finally(function () {
        delete button.dataset.mswBusy;
        button.disabled = false;
        button.removeAttribute('aria-busy');
    });
});

// Zwischengespeicherte Gerätebefehle löschen.
$(document).on('click','#del_savecmd',function () {
    if (debug == 'on') {
        console.debug('#del_savecmd')
    };
    var nm = $(t).attr("nm");
    var def = nm + " delcmds ";
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
});

// Beide Geraeteauswahlen ueber dieselbe asynchrone Speicherfunktion ausfuehren.
function MSwitch_SaveDeviceSelection(values) {
    var names = Array.isArray(values) ? values.filter(Boolean) : String(values||'').split(',').filter(Boolean);
    return MSwitch_Section_Save('devices','devices '+(names.length ? names.join(',') : 'null'),MSwitch_Section_DeviceNames(names.join(',')));
}
$(document).on('click','#aw_dev',function (event) {
    event.preventDefault();
    return MSwitch_SaveDeviceSelection($('[name=affected_devices]').val());
});
$(document).on('click','#aw_new_dev',function (event) {
    event.preventDefault();
    var select = document.getElementById('affected_third_devices');
    if (!select) return;
    return MSwitch_SaveDeviceSelection(Array.from(select.options).map(function (option) { return option.value; }).filter(Boolean).reverse());
});

// Befehlszweige nach ID filtern.
$("#aw_showid").click(function () {
    if (debug == 'on') {
        console.debug('#aw_show')
    };
    //alert("ok");
    showids = document.getElementById('aw_showid1').value;

    // ID-Filter in einem Cookie speichern.
    var jetzt = new Date();
    var Verfall = 1000 * 60 * 60 * 12;
    var Auszeit = new Date(jetzt.getTime() + Verfall);
    document.cookie = "Mswitch_ids_" + devicename + "=" + showids + "; expires=" + Auszeit.toGMTString() + ";";
    if (showids == "") {
        $("[name=noshow]").css("display", "block");
        return;
    }

    $("[name=noshow]").css("display", "none");
    allids = showids.split(",");
    for (i = 0; i < allids.length; i++) {
        test = "[idnumber=" + allids[i] + "]";
        $(test).css("display", "block");
    }


});

// Auswahl im zusätzlichen Befehlsmenü verarbeiten.

$("#detLink select#moreCmds").change(function () {
    //doDetCmd($(this).find("option:selected").attr("data-cmd"));

    var sel = $(this).find("option:selected").attr("new-cmd");
    execbottomline(sel);
    return;
});

// Manuelle Events ueber die bestehende Set-Routine speichern (V6.3 unveraendert).
// Nur die serverseitigen Event-Optionen nachladen: keine Panels ersetzen,
// keine Auswahl, ungespeicherten Trigger/Zuordnungen oder Monitorzustand verwerfen.
// Nach einem erfolgreichen Set mit fehlgeschlagenem Abruf wird nur der Abruf wiederholt.
var mswEventAddBusy = false;
var mswEventAddPendingRefresh = null;
function MSwitch_EventAdd_Status(key, fallback, tone) {
    MSwitch_UI_Feedback('msw-event-add-status',MSwitch_Trigger_Text(key,fallback),
        tone,tone === 'success' ? 3500 : tone === 'pending' ? 0 : 12000);
}
function MSwitch_EventAdd_Wait() {
    MSwitch_EventAdd_Status('js_eventadd_wait','Please finish the current event operation first.','warning');
}
function MSwitch_EventAdd_RefreshChoices(fresh, expected) {
    var source = fresh.getElementById('MSwitchWebTR');
    if (!source || source.getAttribute('nm') !== devicename) throw new Error('MSwitch detail missing');
    var selector = 'select#trigon,select#trigoff,select#trigcmdon,select#trigcmdoff,select#eventtest,select[id^="ideventNR"],select[id^="checkon"],select[id^="checkoff"]';
    var fields = Array.from(document.querySelectorAll(selector));
    var plans = [];
    var confirmed = false;
    fields.forEach(function (field) {
        // Neue, bisher nur lokal vorhandene Verteilerzeilen aus der Servervorlage versorgen.
        var distributor = field.id.indexOf('ideventNR') === 0;
        var next = fresh.getElementById(field.id);
        if (!next && distributor) next = fresh.getElementById('ideventNR');
        var required = distributor || /^(trigon|trigoff|trigcmdon|trigcmdoff|eventtest)$/.test(field.id);
        if (!next || next.tagName !== 'SELECT') {
            if (required) throw new Error('Event choices missing: '+field.id);
            return;
        }
        var remote = Array.from(next.options);
        if (required) {
            // Der Set-Befehl liefert keinen Rueckgabewert; die neuen Optionen bestaetigen den Inhalt.
            if (!expected.every(function (value) {
                return remote.some(function (option) { return option.value === value || option.value === value.trimEnd(); });
            })) throw new Error('Event not present in '+field.id);
            confirmed = true;
        }
        var previous = field.options[field.selectedIndex];
        var selected = field.value;
        var options = remote.map(function (option) { return document.importNode(option,true); });
        // Auch noch nicht gespeicherte oder selbst ergaenzte Auswahlen erhalten.
        if (previous && !options.some(function (option) { return option.value === selected; })) {
            options.unshift(document.importNode(previous,true));
        }
        plans.push({field:field,options:options,selected:selected,hadSelection:!!previous});
    });
    if (!confirmed) throw new Error('No event choices found');
    // Erst nach vollstaendiger Pruefung die echten Selects aktualisieren; Handler bleiben bestehen.
    plans.forEach(function (plan) {
        plan.field.replaceChildren.apply(plan.field,plan.options);
        if (plan.hadSelection) plan.field.value = plan.selected;
        else plan.field.selectedIndex = -1;
    });
    window.MSwitch_UndoReplace(document.getElementById('msw-modern-root'),fresh);
    var section = document.querySelector('details[data-msw-view-key="trigger-1"]');
    var nextSection = fresh.querySelector('details[data-msw-view-key="trigger-1"]');
    if (section && nextSection) section.setAttribute('data-msw-configured',nextSection.getAttribute('data-msw-configured'));
}
$(document).on('click', '#aw_addevent', function (click) {
    click.preventDefault();
    var button = this;
    var field = document.getElementById('add_event');
    var clear = document.getElementById('aw_md20');
    if (!field || button.disabled || mswEventAddBusy) return;
    if (mswSectionBusy || mswSectionPending) { MSwitch_Section_Wait(); return; }
    if (mswTriggerBusy || mswTriggerPendingRefresh || mswEventSaveBusy ||
        (clear && clear.dataset.mswBusy === '1')) {
        MSwitch_EventAdd_Wait();
        return;
    }
    var pending = mswEventAddPendingRefresh;
    var entered = pending ? pending.entered : field.value;
    if (!entered || !entered.trim()) return;
    // Das bisherige Set-Format (Leerzeichen, | und kommagetrennte Events) beibehalten.
    var encoded = entered.replace(/ /g,'[sp]').replace(/\|/g,'[bs]');
    var expected = pending ? pending.expected : encoded.replace(/\[sp\]/g,' ').replace(/\[bs\]/g,'|').split(',').filter(Boolean);
    if (!expected.length) return;
    // Semikolons fuer den FHEM-Befehlsparser als Literal escapen, nicht als Befehlstrenner.
    encoded = encoded.replace(/;/g,';;');
    mswEventAddBusy = true;
    button.disabled = true;
    button.setAttribute('aria-busy','true');
    MSwitch_EventAdd_Status('js_eventadd_pending','Adding event and updating event choices…','pending');
    function refresh() {
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('detail',devicename);
        return window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'}).then(function (response) {
            if (!response.ok) throw new Error('HTTP '+response.status);
            return response.text();
        }).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html');
            MSwitch_EventAdd_RefreshChoices(fresh,expected);
            mswEventAddPendingRefresh = null;
            // Zwischenzeitlich neu eingegebenes bzw. aus dem Monitor uebertragenes Event behalten.
            if (field.value === entered) {
                field.value = '';
                if (window.MSwitch_Modern_DirtySaved) window.MSwitch_Modern_DirtySaved(['trigger-1']);
            }
            MSwitch_EventAdd_Status('js_eventadd_success','Event added. Event choices updated.','success');
        }).catch(function (error) { MSwitch_SaveNotice('refresh',error,false);
            MSwitch_EventAdd_Status('js_eventadd_refresh_failed','Event command accepted, but event choices could not be refreshed. Click Add event again to retry only the refresh.','warning');
        });
    }
    var operation;
    if (pending) {
        operation = refresh();
    } else {
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('cmd','set '+devicename+' addevent '+encoded);
        url.searchParams.set('XHR','1');
        operation = MSwitch_SaveRequest(url,'event',doc=>{MSwitch_EventAdd_RefreshChoices(doc,expected);return true;}).then(function (response) {
            MSwitch_Diag_CheckBlocked(response);
            if (response.trim() !== '') throw new Error('Unexpected command response');
            mswEventAddPendingRefresh = {entered:entered,expected:expected};
            return refresh();
        }).catch(function (error) {
            if (MSwitch_Diag_ShowBlocked(error,'msw-event-add-status')) return;
            MSwitch_EventAdd_Status('js_eventadd_failed','Adding the event could not be confirmed. Check before retrying.','error');
        });
    }
    return operation.finally(function () {
        mswEventAddBusy = false;
        button.disabled = false;
        button.removeAttribute('aria-busy');
    });
});

// MSW_SECTION_AJAX: V6.3, vorhandene Set-Befehle, kein Seitenwechsel.
// Nur vom Server bestaetigte Daten und betroffene Formularbereiche aktualisieren.
var mswSectionBusy = false, mswSectionPending = null;
function MSwitch_Section_Wait() {
    MSwitch_UI_Feedback('msw-section-wait-status',MSwitch_Trigger_Text('js_section_wait','Please finish the current save or refresh first.'),'warning',7000);
}
function MSwitch_Section_Conflict(ignoreUndo) {
    var clear = document.getElementById('aw_md20');
    return (!ignoreUndo && (mswUndoBusy || mswUndoRefreshPending)) || mswSectionBusy || mswSectionPending || mswTriggerBusy || mswTriggerPendingRefresh ||
        mswEventSaveBusy || mswEventAddBusy || mswEventAddPendingRefresh ||
        (clear && clear.dataset.mswBusy === '1') || (typeof formsubmit === 'function' && formsubmit.busy);
}
// Identische V6.3-Reihenfolge wie das bisher serverseitig generierte JavaScript.
// Die Liste der Zweige stammt jetzt aus dem aktuellen DOM, nicht vom Seitenaufruf.
function MSwitch_SerializeBranches(singleBranch) {
    var result = '';
    Array.from(document.querySelectorAll('#msw-modern-root .msw-modern-actions input[id$="-SAVE"]')).forEach(function (base) {
        var key = base.id.slice(0,-5);
        if (singleBranch && key !== singleBranch) return;
        function value(name) { return String($(document.getElementsByName(name+key)).val()); }
        function checked(name) { return $(document.getElementsByName(name+key)).prop('checked') ? '1' : '0'; }
        var first = [value('cmdon'),value('cmdoff'),value('cmdonopt'),value('cmdoffopt')].join('#[NF]')+'#[NF]';
        result += value('devicename')+'#[DN]'+first;
        result = result.replace(/\|/g,'#[SR]');
        result += [value('onatdelay'),value('offatdelay'),value('timesetoff'),value('timeseton'),
            value('conditionon').replace(/\|/g,'(DAYS)'),value('conditionoff').replace(/\|/g,'(DAYS)'),
            value('repeatcount'),value('repeattime'),value('reihe'),value('idreihe'),value('cmdcomment'),
            checked('exit1'),checked('exit2'),value('showreihe'),'0',checked('repeatcond'),
            value('countdownon'),value('countdownoff')].join('#[NF]')+'#[DN]';
    });
    return result;
}
// Nur die Initialisierung der neu geladenen Zweige aus teststart wiederholen;
// kein erneutes teststart, da dieses den Eventmonitor und globale UI-Daten leert.
function MSwitch_Init_RefreshedBranches() {
    var branchArea = document.querySelector('#msw-modern-root .msw-modern-actions');
    if (!branchArea) throw new Error('Branches missing');
    globaldetails2 = 'start';
    branchArea.querySelectorAll('input[id$="-SAVE"]').forEach(function (base) {
        var key = base.id.slice(0,-5);
        if (key.indexOf('FreeCmd-AbsCmd') === 0) return;
        ['on','off'].forEach(function (direction) {
            var command = document.getElementById(key+'_'+direction);
            var options = document.getElementById('cmdset'+direction+key);
            if (command && options) activate(command.value,key+'_'+direction+'_sel',options.value,
                'cmd'+direction+'opt'+key+'1');
        });
    });
    randomdev = Array.from(document.getElementsByClassName('randomidclass')).map(function (el) { return el.id; });
    globaldetails2 = 'undefined';
    Array.from(document.getElementsByClassName('devdetails2')).forEach(function (el) { globaldetails2 += el.value; });
    if (typeof FW_replaceWidgets === 'function') FW_replaceWidgets($(branchArea));
    EXEC1 = branchArea.querySelector('input[id$="-SAVE"]') ? '1' : '0';
    var activeFilter = document.getElementById('aw_showid');
    if (activeFilter) $(activeFilter).off('click.mswReload').on('click.mswReload',function () {
        var input = document.getElementById('aw_showid1');
        if (input) {
            var wanted = input.value.split(',');
            branchArea.querySelectorAll('[name="noshow"]').forEach(function (row) {
                row.style.display = !input.value || wanted.includes(row.getAttribute('idnumber')) ? 'block' : 'none';
            });
        }
    });
}
function MSwitch_Section_DeviceNames(value) {
    return Array.from(new Set(String(value||'').split(',').filter(function (name) {
        return name && name !== 'no_device' && name !== 'null';
    }).map(function (name) { return name.replace(/-AbsCmd[0-9]+$/,''); }))).sort();
}
function MSwitch_Section_Verify(fresh, kind, expected) {
    var saved = JSON.parse(fresh.getAttribute('data-msw-saved-config')||'null');
    if (!saved) throw new Error('Saved configuration missing');
    if (kind === 'devices') return JSON.stringify(MSwitch_Section_DeviceNames(saved.devices)) === JSON.stringify(expected);
    if (kind === 'distributor') return saved.distributor === expected;
    return JSON.stringify(['trigger_on','trigger_off','trigger_cmd_on','trigger_cmd_off'].map(function (key) { return String(saved[key]); })) === JSON.stringify(expected);
}
function MSwitch_Section_Save(kind, command, expected) {
    var root = document.getElementById('msw-modern-root');
    if (!root || typeof window.MSwitch_Modern_RefreshSavedPanels !== 'function') {
        MSwitch_UI_Feedback('msw-section-status',MSwitch_Trigger_Text('js_section_unavailable','Please open the updated MSwitch detail view.'),'error',10000);
        return;
    }
    if (MSwitch_Section_Conflict()) { MSwitch_Section_Wait(); return; }
    var dirty = window.MSwitch_Modern_DirtyGroups ? window.MSwitch_Modern_DirtyGroups() : [];
    // Die Geraeteverwaltung aendert den Bestand und die ID-Auswahl. Nicht gespeicherte
    // Zweige/Verteiler zuerst speichern; niemals stillschweigend verwerfen.
    if (kind === 'devices' && dirty.some(function (key) { return key === 'branches' || key === 'distributor'; })) {
        MSwitch_UI_Feedback('msw-section-status',MSwitch_Trigger_Text('js_section_devices_dirty','Save pending command branches and event routes before changing devices.'),'warning',12000);
        return;
    }
    var keys = kind === 'devices' ? ['devices','branches','distributor'] : [kind];
    var locked = keys.map(function (key) {
        return root.querySelector('details[data-msw-view-key="'+key+'"]');
    }).filter(Boolean).map(function (node) {return {node:node,inert:node.inert};});
    function setLocked(on) {
        locked.forEach(function (entry) {
            entry.node.inert = on || entry.inert;
            if (on) entry.node.setAttribute('aria-busy','true'); else entry.node.removeAttribute('aria-busy');
        });
    }
    function feedback(key,fallback,tone,timeout) {
        MSwitch_UI_Feedback('msw-section-status',MSwitch_Trigger_Text(key,fallback),tone,timeout);
    }
    function refresh() {
        mswSectionBusy = true;
        feedback('js_section_refreshing','Saved — refreshing dependent data…','pending',0);
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('detail',devicename);
        return window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'}).then(function (response) {
            if (!response.ok) throw new Error('HTTP '+response.status);
            return response.text();
        }).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html').getElementById('msw-modern-root');
            if (!fresh || fresh.getAttribute('data-msw-device') !== devicename ||
                !MSwitch_Section_Verify(fresh,kind,expected)) throw new Error('Saved configuration not confirmed');
            window.MSwitch_Modern_RefreshSavedPanels(fresh,kind);
            mswSectionPending = null;
            setLocked(false);
            feedback('js_section_success','Saved. Dependent data updated.','success',3500);
        }).catch(function (error) { MSwitch_SaveNotice('refresh',error,false);
            // Der Set-Befehl wird NICHT erneut gesendet. Abhaengige Karten bleiben
            // solange gesperrt, bis der Serverstand geladen und initialisiert ist.
            feedback('js_section_refresh_failed','Save command accepted, but refresh failed. Retry refresh only.','warning',0);
            var toast = document.getElementById('msw-section-status');
            if (toast) {
                var retry = document.createElement('button');
                retry.type = 'button';retry.classList.add('msw-modern-control');
                retry.textContent = MSwitch_Trigger_Text('trigger_refresh_retry','Retry refresh');
                retry.style.cssText = 'display:block;margin-top:8px;pointer-events:auto';
                retry.addEventListener('click',function () { if (!mswSectionBusy && mswSectionPending) refresh(); });
                toast.appendChild(retry);
            }
        }).finally(function () { mswSectionBusy = false; });
    }
    mswSectionBusy = true;
    setLocked(true);
    feedback('js_section_saving','Saving…','pending',0);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' '+command.replace(/;/g,';;'));
    url.searchParams.set('XHR','1');
    return MSwitch_SaveRequest(url,'section',doc=>{var root=doc.getElementById('msw-modern-root');return root?.getAttribute('data-msw-device')===devicename&&MSwitch_Section_Verify(root,kind,expected);}).then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== '') throw new Error('Unexpected command response');
        mswSectionPending = kind;
        return refresh();
    }).catch(function (error) {
        setLocked(false);
        if(error.reviewStop){MSwitch_UI_Feedback('msw-section-status',error.message,'warning',8000);return;}
        if (MSwitch_Diag_ShowBlocked(error,'msw-section-status')) return;
        feedback('js_section_failed','Saving could not be confirmed. Check before retrying.','error',10000);
    }).finally(function () { mswSectionBusy = false; });
}

// Timer und Trigger speichern.
// MSW_TRIGGER_AJAX: Trigger-Konfiguration ohne sichtbaren Seitenneuaufbau.
var mswTriggerDependencyBaseline, mswTriggerSavedSource, mswTriggerBusy = false;
var mswTriggerPendingRefresh = null;
// MSwitch AJAX v2. Exactly one write, then read-only reconciliation.
window.MSwitch_SaveClient=2;
window.MSwitch_ClientBuild='20261229d';
function MSwitch_SaveNotice(op,err,verified){
    if(MSwitch_Diag_BlockText(err)) return;
    var box=document.getElementById('msw-save-diagnostic')||document.createElement('div');
    box.id='msw-save-diagnostic';
    box.style.cssText='position:fixed;bottom:1em;left:3%;max-width:90%;max-height:45vh;overflow:auto;background:#fff;color:#222;border:2px solid #ad5900;padding:12px;z-index:99999;overflow-wrap:anywhere';
    box.setAttribute('role','alert');
    var tr=MSwitch_Trigger_Text;
    var msg=window.MSwitchTransport.scrub(err.message||err).replace(/<[^>]*>/g,' ').replace(/(fwcsrf|token|password)[=:]\s*[^&\s]+/ig,'$1=***').replace(/\s+/g,' ').trim().slice(0,240);
    if(/^(?:set |get |Unknown argument .*choose one of)/i.test(msg))msg=msg.split(' ').slice(0,3).join(' ').slice(0,50);
    var why=/version|Unknown argument|Unknown command/i.test(msg)?tr('js_save_version','Check JS/Perl versions. Ctrl+F5'):
        /HTTP 4(00|01|03)|csrf/i.test(msg)?tr('js_save_auth','Check session, permissions and CSRF'):
        /HTTP 41[34]/.test(msg)?tr('js_save_size','Request too large'):
        /MSW_TRIGGER_INVALID/.test(msg)?tr('js_save_invalid','Invalid trigger data'):
        /MISMATCH/.test(msg)?tr('js_save_diff','Different saved fields'):
        /fetch|network|abort|timeout/i.test(msg)?tr('js_save_net','Connection interrupted'):
        tr('js_save_reply','Unexpected response');
    box.textContent=verified?tr('js_save_recovered','Confirmed by readback'):tr('js_save_check','Check saved values before retrying');
    var details=document.createElement('details'),title=document.createElement('summary'),area=document.createElement('textarea');
    title.textContent=op+' · '+why;
    area.readOnly=true;area.rows=4;area.style.width='100%';
    area.value=new Date().toISOString()+' MSwitch AJAX v2 '+op+' '+why+' | '+(msg||'empty response');
    details.append(title,area);
    var copy=document.createElement('button');copy.type='button';copy.textContent=tr('js_save_copy','Copy details');
    copy.onclick=function(){area.select();if(navigator.clipboard)navigator.clipboard.writeText(area.value).catch(()=>area.select());else document.execCommand('copy');};
    details.append(copy);
    var close=document.createElement('button');close.type='button';close.textContent='×';close.onclick=()=>box.remove();
    [copy,close].forEach(function(btn){btn.style.cssText='font:inherit;font-weight:400;line-height:1.3;min-height:34px;padding:6px 10px;border:1px solid #aeb8a9;border-radius:5px;color:inherit;background:#f4f6ed;cursor:pointer';});
    box.append(' ',close,details);document.body.append(box);
}
async function MSwitch_SaveRequest(url,op,verify,snapshots){
    const review=['branch','section','trigger'].includes(op);
    let decision='',accepted=[],notice='';
    function updateReview(){
        if(notice)MSwitch_UI_Feedback('msw-review-status',notice,'warning',12000);
        for(const f of accepted){
            if(op==='trigger'){
                const match=/^\.Trigger_time_([1-5])$/.exec(f.branch);
                const input=match&&document.getElementById(['','timeon','timeoff','timeononly','timeoffonly','timeonoffonly'][+match[1]]);
                if(input)input.value=f.after.replaceAll('#[dp]',':').replaceAll('[NEXTTIMER]','␔');
                continue;
            }
            const s=snapshots?.find(x=>x[1]===f.branch);
            if(!s||!s[0].isConnected||generatesaved(s[1])!==s[2]||(s[0].mswLiveSnapshot&&s[0].mswLiveSnapshot()!==s[3]))continue;
            const key=['','cmdon','cmdoff','cmdonopt','cmdoffopt','onatdelay','offatdelay','timeseton','timesetoff','conditionon','conditionoff','repeatcount','repeattime'][+f.col];
            const el=document.getElementsByName(key+f.branch)[0];
            if(!el)continue;
            el.value=String(f.after).replaceAll('#[sp]',' ').replaceAll('#[dp]',':').replaceAll('#[EK1]','(').replaceAll('#[EK2]',')').replaceAll('#[SR]','|').replaceAll('(DAYS)','|');
            s[2]=generatesaved(s[1]);s[3]=s[0].mswLiveSnapshot?.();
        }
    }
    var cmd=url.searchParams.get('cmd'),name=cmd.split(' ')[1],id=Date.now().toString(36)+Math.random().toString(36).slice(2);
    async function post(command,write){
        var body=new URLSearchParams(url.searchParams);
        body.set('cmd',command);
        if(write)body.set('mswRequest',id);
        if(write&&review){body.set('mswReview','1');if(decision)body.set('mswDecision',decision)}
        var ctrl=new AbortController(),timer=setTimeout(()=>ctrl.abort(),20000);
        try{
            var r=await window.MSwitchTransport.request(url.pathname,{method:'POST',body,signal:ctrl.signal,credentials:'same-origin',cache:'no-store'});
            if(!r.ok)throw Error('HTTP '+r.status);
            var text=(await r.text()).trim();
            if(/^\s*</.test(text))throw Error('HTML response');
            MSwitch_Diag_CheckBlocked(text);
            return text;
        }finally{clearTimeout(timer);}
    }
    function valid(t){
        if(op==='sort'){try{var o=JSON.parse(t);return o.device===name&&o.mode===cmd.split(' ')[3]&&typeof o.order==='string';}catch(e){return false;}}
        if(op==='config')return /^MSW_CONFIG_OK:[^\s<>]+$/.test(t);
        return t===({help:'MSW_WRITE_OK',logging:'MSW_WRITE_OK',branch:'MSW_SAVE_OK',trigger:'MSW_TRIGGER_OK',clear:'MSW_EVENT_CLEAR_OK'}[op]||'');
    }
    try{
        if(window.MSwitch_SaveProtocol!==2||window.MSwitch_ClientBuild!==window.MSwitch_ServerBuild)throw Error('JS/Perl version');
        var reply=await post(cmd,true);
        if(review && reply.startsWith('MSW_REVIEW ')){
            const data=JSON.parse(reply.slice(11));
            let picks=[];
            if(data.fixes.length||data.lines.some(x=>x.startsWith('FEHLER'))){
                try{const m=await import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261229d');picks=await m.reviewSave(data)}catch(e){throw Object.assign(Error(data.labels[6]),{reviewStop:true})}
                if(picks===null)throw Object.assign(Error(data.labels[6]),{reviewStop:true});
            }else notice=data.lines.join('\n');
            if(snapshots?.some(s=>!s[0].isConnected||generatesaved(s[1])!==s[2]||(s[0].mswLiveSnapshot&&s[0].mswLiveSnapshot()!==s[3])))throw Object.assign(Error(data.labels[7]),{reviewStop:true});
            accepted=picks.map(i=>data.fixes[i]);
            decision=data.token+':'+picks.join(',');
            reply=await post(cmd,true);
        }
        if(review&&reply.startsWith('MSW_SAVE_ERROR:'))throw Object.assign(Error(reply),{reviewStop:true});
        if(op==='help'&&!reply)reply=await post('get '+name+' uiSaveCheck help',false);
        if(!valid(reply))throw Error(reply||'empty response');
        if(review)updateReview();
        return reply;
    }catch(error){
        if(error.reviewStop)throw error;
        if(MSwitch_Diag_BlockText(error)){if(op==='branch')MSwitch_Diag_ShowBlocked(error,'msw-branch-save-status');throw error;}
        if(!/^(JS\/Perl version|HTTP 4|MSW_.*(?:INVALID|ERROR))/.test(error.message)){
            try{
                if(verify){
                    var u=new URL(location.pathname,location.href);u.searchParams.set('detail',name);
                    var abort=new AbortController(),timeout=setTimeout(()=>abort.abort(),20000);
                    try{
                    var res=await window.MSwitchTransport.request(u,{cache:'no-store',credentials:'same-origin',signal:abort.signal});
                    if(!res.ok||!verify(new DOMParser().parseFromString(await res.text(),'text/html')))throw Error('MISMATCH '+op);
                    }finally{clearTimeout(timeout)}
                    reply='';
                }else{
                    reply=await post('get '+name+' uiSaveCheck '+(op==='trigger'?'trigger '+cmd.split(' ')[3]:op==='help'?'help':op==='logging'?'logging '+cmd.split(' ')[3]:id),false);
                    if(op==='help'&&!reply)reply=await post('get '+name+' uiSaveCheck help',false);
        if(!valid(reply))throw Error(reply||'empty response');
                }
                if(review)updateReview();
                MSwitch_SaveNotice(op,error,true);
                return reply;
            }catch(check){error=Error(error.message+' / '+check.message);}
        }
        MSwitch_SaveNotice(op,error,false);throw error;
    }
}
function MSwitch_SaveBranch(name,command,snapshots){
    var url=new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+name+' '+command);url.searchParams.set('XHR','1');
    return MSwitch_SaveRequest(url,'branch',null,snapshots);
}


function MSwitch_Trigger_Text(key, fallback) {
    var value = MSwitch_UI_Text(key);
    return value === '[' + key + ']' || !value ? fallback : value;
}
function MSwitch_Trigger_DependencySnapshot() {
    var root = document.getElementById('msw-modern-root');
    return JSON.stringify(Array.from(root.querySelectorAll(
        '#add_event,#trigon,#trigoff,#trigcmdon,#trigcmdoff,#Distributor select'
    )).map(function (field) { return [field.id, field.value]; }));
}
// Nur gespeicherte Dependency-Werte in die Baseline uebernehmen.
function MSwitch_Trigger_UpdateDependencyBaseline(kind) {
    if (!mswTriggerDependencyBaseline || !document.getElementById('msw-modern-root')) return;
    var old = JSON.parse(mswTriggerDependencyBaseline);
    var current = JSON.parse(MSwitch_Trigger_DependencySnapshot());
    function group(entry) {
        return entry[0] === 'add_event' ? 'trigger-1' :
            /^(trigon|trigoff|trigcmdon|trigcmdoff)$/.test(entry[0]) ? 'trigger-3' : 'distributor';
    }
    var changed = kind === 'devices' ? 'distributor' : kind;
    // Reihenfolge entspricht den Serverkarten (Events, Verteiler, Triggerdetails).
    mswTriggerDependencyBaseline = JSON.stringify(['trigger-1','distributor','trigger-3'].flatMap(function (key) {
        return (key === changed ? current : old).filter(function (entry) {return group(entry) === key;});
    }));
}
function MSwitch_Trigger_Bind() {
    var root = document.getElementById('msw-modern-root');
    if (!root) return;
    var sel = root.querySelector('#trigdevnew');
    if (sel) {
        mswTriggerSavedSource = DEVICETOTRIGGERSELECT;
        sel.onchange = function () {
            var whitelist = root.querySelector('#triggerwhitelist');
            if (whitelist) whitelist.style.visibility = this.value === 'all_events' ? 'visible' : 'collapse';
        };
    }
    MSwitch_Trigger_BindDetails(root);
    mswTriggerDependencyBaseline = MSwitch_Trigger_DependencySnapshot();
}
function MSwitch_Trigger_BindDetails(root) {
    ['trigon','trigoff','trigcmdoff','trigcmdon'].forEach(function (id) {
        var field = root.querySelector('#'+id);
        if (!field) return;
        var initial = field.value;
        field.onchange = function () {
            if (initial !== field.value) closetrigger(); else opentrigger();
        };
    });
}
async function MSwitch_Trigger_Save(transfer, selectedSource) {
    if (mswSectionBusy || mswSectionPending) { MSwitch_Section_Wait(); return; }
    var root = document.getElementById('msw-modern-root');
    var button = root && root.querySelector('#aw_trig');
    if (!button || !selectedSource || mswTriggerBusy || mswTriggerPendingRefresh || mswEventSaveBusy) return;
    var trigger = button.closest('[data-msw-panel]');
    var changedSource = selectedSource !== mswTriggerSavedSource;
    var reviewedDependency=MSwitch_Trigger_DependencySnapshot(), reviewedSource=mswTriggerSavedSource;
    var dirty = reviewedDependency !== mswTriggerDependencyBaseline;
    if (changedSource && dirty && !(await MSwitch_Dialog.ask(MSwitch_Trigger_Text('trigger_discard_dependent',
        'Changing the trigger device replaces unsaved event and trigger settings. Continue?'),{titleKey:'dialog_change_trigger',actionKey:'dialog_continue',tone:'danger'}))) return;
    if (!root.isConnected || !button.isConnected || mswSectionBusy || mswSectionPending || mswTriggerBusy || mswTriggerPendingRefresh || mswEventSaveBusy || reviewedSource!==mswTriggerSavedSource || reviewedDependency!==MSwitch_Trigger_DependencySnapshot()) return;
    var replaceDependents = changedSource || !dirty;
    var status = root.querySelector('#msw-trigger-save-status');
    if (!status) {
        status = document.createElement('span');
        status.id = 'msw-trigger-save-status';
        status.setAttribute('role','status');
        status.style.cssText = 'display:inline-block;margin:5px 10px;overflow-wrap:anywhere;white-space:normal';
        button.after(status);
    }
    var dependentPanels = Array.from(root.querySelectorAll(
        '[data-msw-view-key="trigger-1"],[data-msw-view-key="trigger-3"],[data-msw-view-key="distributor"]'
    )).map(function (node) { return node.closest('[data-msw-panel]'); });
    function setBusy(busy, lockDependent) {
        mswTriggerBusy = busy;
        trigger.inert = busy;
        trigger.setAttribute('aria-busy',String(busy));
        button.disabled = busy || !!mswTriggerPendingRefresh;
        dependentPanels.forEach(function (panel) { panel.inert = lockDependent; });
    }
    function refresh() {
        setBusy(true,true);
        status.textContent = MSwitch_Trigger_Text('trigger_refreshing','Updating dependent sections…');
        var detailURL = new URL(location.pathname,location.href);
        detailURL.searchParams.set('detail',devicename);
        return window.MSwitchTransport.request(detailURL.href,{credentials:'same-origin',cache:'no-store'}).then(function (response) {
            if (!response.ok) throw new Error('HTTP '+response.status);
            return response.text();
        }).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html').querySelector('#msw-modern-root');
            if (!fresh || typeof window.MSwitch_Modern_RefreshTriggerPanels !== 'function') throw new Error('MSwitch layout missing');
            var monitor = root.querySelector('#eventmonitor');
            var monitoring = monitor && monitor.checked;
            var wasPaused = !!(monitoring && mswEventMonitorPaused);
            // Die bisherige Liste nur bei unveraendertem Ausloesegeraet weiterfuehren.
            var previousEvents = monitoring && !changedSource && Array.isArray(events) ? events.slice() : [];
            window.MSwitch_Modern_RefreshTriggerPanels(fresh,replaceDependents);
            DEVICETOTRIGGERSELECT = selectedSource;
            TRIGGERDEVICEHTML = selectedSource;
            mswTriggerSavedSource = selectedSource;
            if (replaceDependents) {
                DISTRIBUTLINES = Array.from(root.querySelectorAll('#Distributor select[id^="ideventNR"]')).reduce(function (max,element) {
                    var n = Number(element.id.slice('ideventNR'.length));
                    return Number.isInteger(n) ? Math.max(max,n+1) : max;
                },0);
                var newMonitor = root.querySelector('#eventmonitor');
                if (newMonitor) {
                    newMonitor.checked = !!monitoring;
                    MSwitch_EventMonitor_Set(newMonitor,previousEvents,wasPaused);
                } else { events = []; mswEventMonitorPaused = false; }
                MSwitch_Trigger_Bind();
            }
            MSwitch_EventSave_Sync(MSwitch_EventSave_State(fresh.ownerDocument || document));
            mswTriggerPendingRefresh = null;
            setBusy(false,false);
            status.textContent = '✓ ' + MSwitch_Trigger_Text('trigger_saved','Device and time control saved');
            if (MSwitch_EventSave_State(document) === 'on') MSwitch_LiveEventSchedule();
        }).catch(function (error) { MSwitch_SaveNotice('refresh',error,false);
            // Der Set-Befehl war erfolgreich. Nicht nochmals speichern, sondern nur die Ansicht nachladen.
            mswTriggerPendingRefresh = refresh;
            setBusy(false,true);
            status.textContent = MSwitch_Trigger_Text('trigger_refresh_failed','Saved, but dependent sections could not be refreshed.');
            var retry = document.createElement('button');
            retry.type = 'button';retry.classList.add('msw-modern-control');
            retry.textContent = MSwitch_Trigger_Text('trigger_refresh_retry','Retry refresh');
            retry.addEventListener('click',function () { if (!mswTriggerBusy) refresh(); });
            status.appendChild(document.createTextNode(' '));
            status.appendChild(retry);
        });
    }
    MSwitch_LiveEventInvalidate();
    setBusy(true,true);
    status.textContent = MSwitch_Trigger_Text('trigger_saving','Saving…');
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' set_trigger_ajax '+transfer);
    url.searchParams.set('XHR','1');
    MSwitch_SaveRequest(url,'trigger').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== 'MSW_TRIGGER_OK') throw new Error(response);
        if (window.MSwitch_Modern_DirtySaved) window.MSwitch_Modern_DirtySaved(['trigger-0']);
        mswTriggerPendingRefresh = refresh;
        return refresh();
    }).catch(function (error) {
        setBusy(false,false);
        if(error.reviewStop){status.textContent=error.message;return;}
        var blocked = MSwitch_Diag_BlockText(error);
        if (blocked) { status.textContent = blocked; MSwitch_Diag_ShowBlocked(error,'msw-trigger-blocked-status'); return; }
        status.textContent = MSwitch_Trigger_Text('trigger_save_failed','Saving could not be confirmed. Check the current values before trying again.');
    });
}

$(document).on('click','#aw_trig',function () {
    if (mswEventAddBusy || mswEventAddPendingRefresh) { MSwitch_EventAdd_Wait(); return; }
    if (debug == 'on') {
        console.debug('#aw_trig')
    };
    var nm = $(t).attr("nm");
    trigdev = $("[name=trigdevnew]").val();

    timeon = $("[name=timeon]").val();
    if (typeof (timeon) == "undefined") {
        timeon = "NoTimer"
    };
    if (timeon == "") {
        timeon = "NoTimer"
    };

    timeoff = $("[name=timeoff]").val();
    if (typeof (timeoff) == "undefined") {
        timeoff = "NoTimer"
    };
    if (timeoff == "") {
        timeoff = "NoTimer"
    };

    timeononly = $("[name=timeononly]").val();
    if (typeof (timeononly) == "undefined") {
        timeononly = "NoTimer"
    };
    if (timeononly == "") {
        timeononly = "NoTimer"
    };

    timeoffonly = $("[name=timeoffonly]").val();
    if (typeof (timeoffonly) == "undefined") {
        timeoffonly = "NoTimer"
    };
    if (timeoffonly == "") {
        timeoffonly = "NoTimer"
    };

    timeonoffonly = $("[name=timeonoffonly]").val();
    if (typeof (timeonoffonly) == "undefined") {
        timeonoffonly = "NoTimer"
    };
    if (timeonoffonly == "") {
        timeonoffonly = "NoTimer"
    };

    trigdevcond = $("[name=triggercondition]").val();
    if (typeof (trigdevcond) == "undefined") {
        //alert ("cond undef");
        trigdevcond = "NoCondition";
    }
    if (trigdevcond == "") {
        //alert("cond leer");
        trigdevcond = "NoCondition";
    }

    //trigdevcond= str2hex(trigdevcond);

    //alert(trivdevcondHEX);

    //trigdevcond = trigdevcond.replace(/\\./g,'#[pt]');
    //trigdevcond = trigdevcond.replace(/:/g,'#[dp]');
    //trigdevcond= trigdevcond.replace(/~/g,'#[ti]');
    trigdevcond = trigdevcond.replace(/ /g, '#[sp]');

    trigwhite = $("[name=triggerwhitelist]").val();

    var transfer = trigdev + " " + timeon + " " + timeoff + " " + timeononly + " " + timeoffonly + " " + timeonoffonly + " " +
        trigdevcond + " " + trigwhite + " ";
    transfer = transfer.replace(/\n/g, '[NEXTTIMER]');
    transfer = transfer.replace(/\u2424/g, '[NEXTTIMER]');

    //alert(transfer);
    transfer = str2hex(transfer);

    if (document.getElementById('msw-modern-root') && typeof window.MSwitch_Modern_RefreshTriggerPanels === 'function') {
        const bytes=new TextEncoder();
        const fields=[trigdev,timeon,timeoff,timeononly,timeoffonly,timeonoffonly,trigdevcond,trigwhite||''];
        const wire=fields.map(v=>Array.from(bytes.encode(String(v).replace(/\r\n?|\n|\u2424/g,'[NEXTTIMER]')),n=>n.toString(16).padStart(2,'0')).join(''));
        MSwitch_Trigger_Save('v2.'+wire.join('.'),trigdev);
    } else {
        var def = nm + " set_trigger  " + transfer;
        location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
    }
});

// -----------------------------------------------------------------------------
// Eingabefelder und Befehlszweig-Editor
// -----------------------------------------------------------------------------

// Passt die Anzahl sichtbarer Zeilen eines Textfelds an seinen Inhalt an.
function checklines(name) {
    if (checkfield != name) {
        text = $("[name=" + name + "]").val();
        var zeilen = 0;
        var pos = 0;
        while (pos !== -1) {
            zeilen++;
            pos = text.indexOf("\n", pos + 1);
        }
        checkfield = name;
        if (zeilen < 10) {
            zeilen = 10;
        }

        if (zeilen > 100) {
            zeilen = 100;
        }

        $("[name=" + name + "]").attr('rows', zeilen);
    }
    return;
}



// Blendet die Raw-Definition ein oder aus.
function raw() {
    if ($("#rawDef").length > 0) {
        $("#rawDef").remove();
        return;
    }

    window.MSwitchTransport.command(FW_root + '?cmd=set ' + devicename + ' getraw &XHR=1', function (data) {
        raw1(data)
    });
    return;
}

// Erzeugt das Textfeld mit der HEX-kodierten Raw-Definition.
function raw1(data) {
    var textAreaStyle = typeof AddCodeMirror == 'function' ? 'opacity:0' : '';
    $("#content").append('<div id="rawDef">' +
        '<textarea id="td_rawDef" rows="25" cols="60" style="width:99%; ' +
        textAreaStyle + '"/>' +
        '<br><br></div>');

    data = 'defmod ' + devicename + ' MSwitch HEX ' + data;
    document.getElementById('td_rawDef').value = data;

    $('html, body').animate({ scrollTop: $("#rawDef").offset().top }, 100);
    return;
}

// Öffnet den Editor des Befehlszweigs und merkt sich den Ausgangszustand.
function showedit(data) {
    field = data + "-EDIT";
    field1 = data + "-PLAIN";
    field2 = data + "-BUTTON";
    field3 = data + "-SAVE";

    fieldx = field.replace(/\./, '\\.');
    field1x = field1.replace(/\./, '\\.');
    field2x = field2.replace(/\./, '\\.');
    field3x = field3.replace(/\./, '\\.');

    if ($("#" + field3x).val() == "empty") {
        inhalt = generatesaved(data);
        $("#" + field3x).val(inhalt);
    }

    $("[name=" + fieldx + "]").css("display", "");
    $("[name=" + field1x + "]").css("display", "none");

    newname = $("#" + field2x).attr('text1');

    document.getElementById(field2).value = newname;

    check = "javascript: hideedit(\"" + data + "\") ";
    $("[name=" + field2x + "]").attr('onClick', check);

    field10 = data + "-SAVE-BUTTON";
    field10 = field10.replace(/\./, '\\.');

    $("#" + field10).css("display", "none");
    return;
}

// Schließt den Editor, aktualisiert die Kurzansicht und prüft auf Änderungen.
function hideedit(data) {
    datax = data.replace(/\./, '\\.');

    fieldx = datax + "-EDIT";
    field1x = datax + "-PLAIN";
    field2x = datax + "-BUTTON";
    field3x = datax + "_plain1";
    field6x = datax + "_plain2";

    $("[name=" + fieldx + "]").css("display", "none");
    $("[name=" + field1x + "]").css("display", "block");

    newname = $("#" + field2x).attr('text2');
    document.getElementById(field2).value = newname;

    check = "javascript: showedit(\"" + data + "\") ";
    $("[name=" + field2x + "]").attr('onClick', check);

    field4x = datax + "_on";
    inhalt1 = "CMD1: " + $('#' + field4x + '').val();

    field5x = "cmdonopt" + datax + "1";
    inhalt2 = $('#' + field5x + '').val();

    newinhalt = inhalt1 + " " + inhalt2;

    field4x = datax + "_off";
    inhalt1 = "CMD2: " + $('#' + field4x + '').val();
    field5x = "cmdoffopt" + datax + "1";
    inhalt2 = $('#' + field5x + '').val();
    newinhalt1 = inhalt1 + " " + inhalt2;
    devicetypetest = $("[name=devicename" + datax + "]").val();
    let result = devicetypetest.match(/FreeCmd-AbsCmd.*/ig);

    if (result == null) {
        $("#" + field3x + "").text(newinhalt);
        $("#" + field6x + "").text(newinhalt1);
    } else {
        cmdonopt = $("[name=cmdonopt" + datax + "]").val();
        cmdoffopt = $("[name=cmdoffopt" + datax + "]").val();
        textbreak = $("#" + field3x + "").attr('cut');

        if (cmdonopt.length > textbreak) {
            $("#" + field3x + "").text("" + $("#" + field3x + "").attr('text'));
        } else {
            $("#" + field3x + "").text("CMD1: cmd " + cmdonopt);
        }

        if (cmdoffopt.length > textbreak) {
            $("#" + field6x + "").text("" + $("#" + field3x + "").attr('text'));
        } else {
            $("#" + field6x + "").text("CMD2: cmd " + cmdoffopt);
        }
    }

    var inhalt = generatesaved(data);
    var testfeld = datax + "-SAVE";
    var testinhalt = $("#" + testfeld).val();

    if (testinhalt != inhalt) {
        field10 = datax + "-SAVE-BUTTON";
        $("#" + field10).css("display", "block");
    }
    return;
}

// -----------------------------------------------------------------------------
// Konfigurationsgerät und Undo
// -----------------------------------------------------------------------------

// Config-Service ueber vorhandene lokale Installationsroutine anlegen.
// Nur nach ausdruecklicher Serverbestaetigung den Kopfzeilen-Button umschalten.
function instconf(button) {
    button = button || document.getElementById('msw-header-config-service');
    if (!button || button.disabled) return;
    if (button.dataset.mswConfigDevice) { openconf(button); return; }
    var caption = button.querySelector('small');
    if (!caption) return;
    var oldText = caption.textContent;
    var oldTitle = button.title;
    var pending = MSwitch_Trigger_Text('js_config_installing','Installing Config-Service…');
    button.disabled = true;
    button.setAttribute('aria-busy','true');
    caption.textContent = pending;
    button.title = pending;
    MSwitch_UI_Feedback('msw-config-status',pending,'pending',0);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' createconf ajax');
    url.searchParams.set('XHR','1');
    return MSwitch_SaveRequest(url,'config').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        var match = response.trim().match(/^MSW_CONFIG_OK:([^\s<>]+)$/);
        if (!match) throw new Error('Installation not confirmed');
        CONFIGD = match[1];
        button.dataset.mswConfigDevice = CONFIGD;
        button.classList.add('is-installed');
        caption.textContent = MSwitch_Trigger_Text('js_openconf','Installed – open device');
        button.title = caption.textContent;
        MSwitch_UI_Feedback('msw-config-status',MSwitch_Trigger_Text('js_config_installed','Config-Service installed successfully.'),'success',6500);
    }).catch(function (error) {
        caption.textContent = oldText;
        button.title = oldTitle;
        if (MSwitch_Diag_ShowBlocked(error,'msw-config-status')) return;
        MSwitch_UI_Feedback('msw-config-status',MSwitch_Trigger_Text('js_config_failed','Installation could not be confirmed. Check FHEM log before retrying.'),'error',12000);
    }).finally(function () {
        button.disabled = false;
        button.removeAttribute('aria-busy');
    });
}

// Oeffnet das vorhandene Konfigurationsgeraet in einem neuen Tab.
function openconf(button) {
    var nm = (button && button.dataset.mswConfigDevice) || CONFIGD;
    if (!nm) return;
    var co = new URL(location.pathname,location.href);
    co.searchParams.set('detail',nm);
    window.open(co.href);
}

// -----------------------------------------------------------------------------
// Befehlsdetails und Vergleich des Bearbeitungsstands
// -----------------------------------------------------------------------------

// >>> MSW_MODERN_BRANCH_INFO BEGIN: nativer FHEM-Dialog, nur lesende Ansicht.
function MSwitch_Modern_BranchInfo(root, values) {
    function label(key) {
        return MSwitch_UI_Text(key).replace(/:\s*$/, '');
    }
    function element(tag, cls, value) {
        var el = document.createElement(tag);
        if (cls) el.className = cls;
        if (value !== undefined) el.textContent = value == null || value === '' ? '—' : String(value);
        return el;
    }
    function field(name, value, code) {
        var item = element('div', 'msw-branch-info-field');
        item.appendChild(element('div', 'msw-branch-info-label', name));
        item.appendChild(element(code ? 'pre' : 'div', code ? 'msw-branch-info-code' : 'msw-branch-info-value',
            value == null || value === '' ? '—' : value));
        return item;
    }
    function card(n, cmd, condition, delay, time) {
        var section = element('section', 'msw-branch-info-card');
        section.appendChild(element('h3', 'msw-branch-info-card-title', 'CMD' + n));
        var fields = element('div', 'msw-branch-info-fields');
        // Die zusammenfassende CMD-Kennung steht bereits in der Karten-Ueberschrift.
        // Nur diese Kennung entfernen; Befehle und Bedingungen unveraendert anzeigen.
        var command = String(cmd == null ? '' : cmd).replace(new RegExp('^CMD' + n + ':\\s*', 'i'), '');
        fields.appendChild(field(label('command_label'), command, true));
        fields.appendChild(field(label('js_condition' + n), condition, true));
        fields.appendChild(field(label('js_delay' + n),
            [delay, time].filter(function (v) { return v != null && v !== ''; }).join(' '), false));
        section.appendChild(fields);
        return section;
    }
    var title = label('branches') + ' · ' + label('info');
    var panel = element('div', 'msw-branch-info');
    panel.id = 'msw-branch-info';
    panel.appendChild(card(1, values.cmd1, values.condon, values.onatdelay1, values.onatdelay2));
    panel.appendChild(card(2, values.cmd2, values.condoff, values.offatdelay1, values.offatdelay2));
    var repeat = element('div', 'msw-branch-info-repeat');
    repeat.appendChild(field(label('js_repeats'), values.repeatcount, false));
    if (values.repeattime != null && values.repeattime !== '') {
        repeat.appendChild(field(label('js_repeatdelay'), values.repeattime, false));
    }
    panel.appendChild(repeat);

    if (!document.getElementById('msw-branch-info-style')) {
        var style = document.createElement('style');
        style.id = 'msw-branch-info-style';
        style.textContent = `
.ui-dialog.msw-branch-info-dialog:has(#msw-branch-info) {
    box-sizing:border-box; max-width:calc(100vw - 24px);
    padding:0!important; border:1px solid var(--msw-border)!important;
    border-radius:12px!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important; box-shadow:0 12px 36px rgba(0,0,0,.24);
    font:14px/1.45 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
}
.msw-branch-info-dialog .ui-dialog-titlebar {
    box-sizing:border-box; display:block!important; min-height:44px;
    padding:10px 14px!important; background:var(--msw-soft)!important;
    background-image:none!important; color:var(--msw-accent)!important;
    border:0!important; border-bottom:1px solid var(--msw-border)!important;
    border-radius:11px 11px 0 0!important;
}
.msw-branch-info-dialog .ui-dialog-titlebar .ui-dialog-title {
    display:block!important; color:var(--msw-accent)!important; font-weight:650;
    font-size:16px; white-space:normal; overflow-wrap:anywhere;
}
.msw-branch-info-dialog .ui-dialog-content {
    box-sizing:border-box; padding:12px!important; min-width:0!important;
    max-height:calc(100vh - 128px); max-height:calc(100dvh - 128px);
    overflow:auto!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important;
}
#msw-branch-info, #msw-branch-info * {box-sizing:border-box}
#msw-branch-info {
    width:100%; min-width:0; display:grid;
    grid-template-columns:repeat(2,minmax(0,1fr)); gap:10px;
    text-align:left; white-space:normal; color:var(--msw-ink);
}
#msw-branch-info .msw-branch-info-card {
    min-width:0; overflow:hidden; background:var(--msw-card);
    border:1px solid var(--msw-border); border-radius:8px;
}
#msw-branch-info .msw-branch-info-card-title {
    margin:0; padding:9px 11px; background:var(--msw-soft);
    color:var(--msw-accent); font:650 15px/1.4 system-ui,sans-serif;
    border-bottom:1px solid var(--msw-border);
}
#msw-branch-info .msw-branch-info-fields {display:grid; gap:11px; padding:11px; min-width:0}
#msw-branch-info .msw-branch-info-field {min-width:0}
#msw-branch-info .msw-branch-info-label {
    margin:0 0 4px; color:var(--msw-muted); font-weight:600; font-size:12px;
}
#msw-branch-info .msw-branch-info-code {
    margin:0; padding:8px; max-width:100%; min-width:0;
    background:var(--msw-bg); color:var(--msw-ink);
    border:1px solid var(--msw-border); border-radius:6px;
    font:13px/1.5 ui-monospace,SFMono-Regular,Consolas,monospace;
    white-space:pre-wrap; overflow-wrap:anywhere; word-break:normal;
    overflow:visible; max-height:none;
}
#msw-branch-info .msw-branch-info-value {
    color:var(--msw-ink); font-size:13px; white-space:pre-wrap; overflow-wrap:anywhere;
}
#msw-branch-info .msw-branch-info-repeat {
    grid-column:1/-1; display:grid; grid-template-columns:repeat(auto-fit,minmax(min(150px,100%),1fr));
    gap:10px; padding:10px 12px; background:var(--msw-bg);
    border:1px solid var(--msw-border); border-radius:6px;
}
#msw-branch-info .msw-branch-info-repeat .msw-branch-info-value {font-weight:600; font-size:15px}
.msw-branch-info-dialog .ui-dialog-buttonpane {
    margin:0!important; padding:10px 12px!important; border:0!important;
    border-top:1px solid var(--msw-border)!important;
    border-radius:0 0 11px 11px; background:var(--msw-card)!important;
}
.msw-branch-info-dialog .ui-dialog-buttonpane button {
    min-width:88px; min-height:36px; margin:0!important; padding:8px 18px!important;
    border:1px solid var(--msw-accent)!important; border-radius:6px!important;
    background:var(--msw-accent)!important; background-image:none!important;
    color:var(--msw-bg)!important; font:inherit!important; font-weight:600!important;
}
.msw-branch-info-dialog .ui-dialog-buttonpane button:focus-visible {
    outline:2px solid var(--msw-accent); outline-offset:2px;
}
.ui-widget-overlay.msw-branch-info-overlay {
    background:rgba(0,0,0,.32)!important; background-image:none!important; opacity:1!important;
}
@media (max-width:720px) {
    #msw-branch-info {grid-template-columns:minmax(0,1fr)}
    .msw-branch-info-dialog .ui-dialog-content {padding:10px!important}
    .msw-branch-info-dialog .ui-dialog-buttonpane .ui-dialog-buttonset {float:none!important; width:100%}
    .msw-branch-info-dialog .ui-dialog-buttonpane button {width:100%; min-height:44px}
}
`;
        document.head.appendChild(style);
    }
    var previousOverlays = Array.from(document.querySelectorAll('.ui-widget-overlay'));
    // Textwerte wurden ausschliesslich per textContent eingesetzt; keine Befehlsausfuehrung.
    FW_okDialog(panel.outerHTML);

    function decorate() {
        var info = document.getElementById('msw-branch-info');
        var dialog = info && info.closest('.ui-dialog');
        var content = info && info.closest('.ui-dialog-content');
        if (!dialog || !content) return false;
        if (typeof dialog.mswBranchInfoCleanup === 'function') dialog.mswBranchInfoCleanup();
        dialog.classList.add('msw-branch-info-dialog');
        var keys = ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'];
        function theme() {
            var palette = window.getComputedStyle(root);
            keys.forEach(function (key) {
                var value = palette.getPropertyValue(key).trim();
                if (value) dialog.style.setProperty(key, value);
            });
        }
        theme();
        var overlays = Array.from(document.querySelectorAll('.ui-widget-overlay')).filter(function (overlay) {
            return previousOverlays.indexOf(overlay) === -1;
        });
        var overlay = overlays.length === 1 ? overlays[0] : null;
        if (overlay) overlay.classList.add('msw-branch-info-overlay');
        var widget = $(content);
        var observer = typeof MutationObserver !== 'undefined' ? new MutationObserver(theme) : null;
        if (observer) observer.observe(root, {attributes:true, attributeFilter:['style']});
        function fit() {
            if (!dialog.isConnected || !dialog.contains(info)) { cleanup(); return; }
            try {
                widget.dialog('option', {
                    title:title,
                    width:Math.max(1, Math.min(860, window.innerWidth - 24)),
                    height:'auto',
                    maxHeight:Math.max(120, window.innerHeight - 24),
                    position:{my:'center', at:'center', of:window, collision:'fit'}
                });
            } catch (e) {
                // Bei aelteren FHEMWEB-Versionen bleiben der native Dialog und CSS nutzbar.
            }
        }
        function cleanup() {
            window.removeEventListener('resize', fit);
            if (observer) observer.disconnect();
            if (overlay) overlay.classList.remove('msw-branch-info-overlay');
            dialog.classList.remove('msw-branch-info-dialog');
            keys.forEach(function (key) { dialog.style.removeProperty(key); });
            widget.off('dialogclose.mswBranchInfo', cleanup);
            delete dialog.mswBranchInfoCleanup;
        }
        dialog.mswBranchInfoCleanup = cleanup;
        widget.one('dialogclose.mswBranchInfo', cleanup);
        window.addEventListener('resize', fit);
        fit();
        return true;
    }
    if (!decorate()) window.setTimeout(decorate, 0);
}
// <<< MSW_MODERN_BRANCH_INFO END

// Zeigt die Details des ausgewählten Befehlszweigs an.
function Fullinf(data) {
    data = data.replace(/\./, '\\.');

    condon = $("#conditionon" + data + "").val();
    condoff = $("#conditionoff" + data + "").val();
    cmd1 = $("#" + data + "_plain1").text();
    cmd2 = $("#" + data + "_plain2").text();
    onatdelay1 = $("[name=onatdelay" + data + "] option:selected").text();
    onatdelay2 = $("#timeseton" + data).val();
    offatdelay1 = $("[name=offatdelay" + data + "] option:selected").text();
    offatdelay2 = $("#timesetoff" + data).val();
    repeatcount = $("[name=repeatcount" + data + "]").val();
    repeattime = $("[name=repeattime" + data + "]").val();

    devicetypetest = $("[name=devicename" + data + "]").val();
    let result = devicetypetest.match(/FreeCmd-AbsCmd.*/ig);

    if (result == null) {
        condon = $("#conditionon" + data + "").val();
        condoff = $("#conditionoff" + data + "").val();
    } else {
        condon = $("[name=cmdonopt" + data + "]").val();
        condoff = $("[name=cmdoffopt" + data + "]").val();
    }

    var modernRoot = document.getElementById('msw-modern-root');
    if (modernRoot) {
        MSwitch_Modern_BranchInfo(modernRoot, {
            cmd1:cmd1, cmd2:cmd2, condon:condon, condoff:condoff,
            onatdelay1:onatdelay1, onatdelay2:onatdelay2,
            offatdelay1:offatdelay1, offatdelay2:offatdelay2,
            repeatcount:repeatcount, repeattime:repeattime
        });
        return;
    }

    text = "<table width='100%' border='0'>";
    text = "<tr>";
    text += "<td>Cmd1:&nbsp;</td>";
    text += "<td>" + cmd1 + "</td>";
    text += "</tr>"
    text += "<td>Cmd2:&nbsp;</td>";
    text += "<td>" + cmd2 + "</td>";
    text += "</tr>"
    text += "<td>" + MSwitch_UI_Text("js_condition1") + "&nbsp;</td>";
    text += "<td>" + condon + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_condition2") + "&nbsp;</td>";
    text += "<td>" + condoff + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_delay1") + "&nbsp;</td>";
    text += "<td>" + onatdelay1 + " " + onatdelay2 + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_delay2") + "&nbsp;</td>";
    text += "<td>" + offatdelay1 + " " + offatdelay2 + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_repeats") + "&nbsp;</td>";
    text += "<td>" + repeatcount + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_repeatdelay") + "&nbsp;</td>";
    text += "<td>" + repeattime + "</td>";
    text += "</tr>";
    text += "</table>";
    FW_okDialog(text);
    return;
}

// Erzeugt eine Vergleichszeichenfolge aus den Werten des Befehlszweigs.
function generatesaved(data) {
    datax = data.replace(/\./, '\\.');

    devicetypetest = $("[name=devicename" + datax + "]").val();
    let result = devicetypetest.match(/FreeCmd-AbsCmd.*/ig);

    //return;
    if (result == null) {
        condon = $("#conditionon" + datax + "").val();
        condoff = $("#conditionoff" + datax + "").val();

        cmd1 = $("#" + datax + "_plain1").text();
        cmd2 = $("#" + datax + "_plain2").text();

        showreihe = $("[name=showreihe" + datax + "] option:selected").text();
        idreihe = $("[name=idreihe" + datax + "] option:selected").text();
        prioreihe = $("[name=reihe" + datax + "] option:selected").text();
        onatdelay1 = $("[name=onatdelay" + datax + "] option:selected").text();
        onatdelay2 = $("#timeseton" + datax).val();
        offatdelay1 = $("[name=offatdelay" + datax + "] option:selected").text();
        offatdelay2 = $("#timesetoff" + data).val();

        repeatcount = $("[name=repeatcount" + datax + "]").val();
        repeattime = $("[name=repeattime" + datax + "]").val();
        //cmdonopt=$("[name=cmdonopt"+data+"]").text();
        data1 = "ID:" + idreihe + "_Anzeige:" + showreihe + "_Prio" + prioreihe + "_" + condon + condoff + cmd1 + cmd2 +
            onatdelay1 + offatdelay1 + onatdelay2 + offatdelay2 + repeatcount + repeattime;
    } else {
        cmdonopt = $("[name=cmdonopt" + datax + "]").val();
        cmdoffopt = $("[name=cmdoffopt" + datax + "]").val();
        showreihe = $("[name=showreihe" + datax + "] option:selected").text();
        idreihe = $("[name=idreihe" + datax + "] option:selected").text();
        prioreihe = $("[name=reihe" + datax + "] option:selected").text();
        onatdelay1 = $("[name=onatdelay" + datax + "] option:selected").text();
        onatdelay2 = $("#timeseton" + data).val();
        offatdelay1 = $("[name=offatdelay" + datax + "] option:selected").text();
        offatdelay2 = $("#timesetoff" + data).val();
        repeatcount = $("[name=repeatcount" + datax + "]").val();
        repeattime = $("[name=repeattime" + datax + "]").val();
        data1 = "ID:" + idreihe + "_Anzeige:" + showreihe + "_Prio" + prioreihe + "_" + cmdonopt + cmdoffopt + onatdelay1 +
            offatdelay1 + onatdelay2 + offatdelay2 + repeatcount + repeattime;
    }
    data1 = data1.replace(LANGUAGE !== "DE" && LANGUAGE !== "EN" ? /[^0-9a-zA-Z\u00C0-\uFFFF]/g : /[^0-9a-zA-Z]/g, "");
    return data1;
}

async function testfeld(data) {
    await MSwitch_Dialog.notice($("[name=cmdonopt" + data + "]").val());
    $("[name=cmdonopt" + data + "]").val("changed");

    return;
}

// Öffnet sämtliche Befehlszweig-Editoren.
function editall() {
    $.each($("[name$='-BUTTON']"), function (key) {
        var feld = this.id;
        feld = feld.replace(/-BUTTON/g, "");
        showedit(feld);
        return;
    });
    return;
}

// Schließt die geöffneten Befehlszweig-Editoren.
function closeall() {
    $.each($("[name$='-BUTTON']"), function (key) {
        var feld = this.id;
        feldx = feld.replace(/\./, '\\.');
        //alert(feld);
        var tfeld = feldx.replace(/-BUTTON/g, "");
        var field1 = tfeld + "-PLAIN";
        var css = $("[name=" + field1 + "]").css('display');

        if (css == 'none') {
            tfeld = tfeld.replace(/\\\./, '.');
            hideedit(tfeld);
        }
        return;
    });
    return;
}

// Verarbeitet die Auswahl im zusätzlichen Befehlsmenü.
function execbottomline(data) {
    if (data == 'rawDef') {
        raw();
        $('#moreCmds option').removeAttr('selected');
    }
    if (data == 'reset') {
        reset('check')
        $('#moreCmds option').removeAttr('selected');
    }
}

// -----------------------------------------------------------------------------
// Zeichenketten und HEX-Kodierung
// -----------------------------------------------------------------------------

// Konvertiert Zeichen in die bisherige MSwitch-HEX-Darstellung.
function str2hex(arg) {
    var result = "";
    for (i = 0; i < arg.length; i++) {
        hex = arg.charCodeAt(i).toString(16);
        result += ("0" + hex).slice(-2) + " ";
    }

    /*
    2021.10.23 17:32:50 0:ä Ã¤ -> c3 a4
    2021.10.23 17:32:50 0:ö Ã¤ -> c3 b6
    2021.10.23 17:32:50 0:ü Ã¤ -> c3 bc
    2021.10.24 06:03:46 0:Ä Ã„ -> c3 84   c4
    2021.10.24 06:03:46 0:Ö Ã– -> c3 96   d6
    2021.10.24 06:03:46 0:Ü Ãœ -> c3 9c   dc
    2021.10.24 06:03:46 0:ß ÃŸ -> c3 9f    df*/

    result = result.replace(/e4/g, 'c3 a4');
    result = result.replace(/f6/g, 'c3 b6');
    result = result.replace(/fc/g, 'c3 bc');
    result = result.replace(/c4/g, 'c3 84');
    result = result.replace(/d6/g, 'c3 96');
    result = result.replace(/dc/g, 'c3 9c');
    result = result.replace(/df/g, 'c3 9f');

    result = result.replace(/ /g, '');

    return result;
}

// Erzeugt aus den HEX-Zeichenpaaren eine Zeichenkette.
function hext2str(arg) {
    var j;
    var hexes = arg.match(/.{1,2}/g) || [];
    var result = "";
    for (j = 0; j < hexes.length; j++) {
        result += String.fromCharCode(parseInt(hexes[j], 16));
    }
    return result;
}


/* MSW_MODERN_STABLE_WIDTH: only the modern detail view. */
(function () {
    var style = document.createElement('style');
    style.id = 'msw-modern-stable-width';
    style.textContent = [
        'html:has(#msw-modern-root) {scrollbar-gutter:stable}',
        '#msw-modern-root {display:block;width:100%!important;max-width:100%!important;min-width:0!important;box-sizing:border-box}',
        '#content :is(table,div):has(#msw-modern-root) {min-width:0;box-sizing:border-box}',
        '#content table:has(#msw-modern-root) {width:100%!important;max-width:100%!important;table-layout:fixed}',
        '#content div:has(#msw-modern-root) {width:100%;max-width:100%}',
        '#msw-modern-root :is(select,input,textarea) {min-width:0;max-width:100%}',
        '#msw-modern-root :is(.msw-modern-card,.msw-modern-actions) {min-width:0;max-width:100%}'
    ].join('\n');
    if (!document.getElementById(style.id)) document.head.appendChild(style);
})();


;(()=>{
 const panel=document.querySelector('#msw-all-debug [data-rule-admin]');
 if(!panel&&!document.querySelector('[data-msw-learn]'))return;
 if(document.getElementById('msw-learning-style'))return;
 const t=window.MSwitch_UI_Texts||{};
 const style=document.createElement('style');style.id='msw-learning-style';
 style.textContent=[
 '#msw-all-debug [data-rule-admin]','#msw-all-debug [data-learning-stats]',
 '#msw-all-debug .msw-load>div:has([data-load="mode"])',
 '#msw-all-debug .msw-load>div:has([data-load="Learning"])',
 '#msw-all-debug .msw-load>div:has([data-load="Rules"])',
 'dt:has(+dd[data-msw-learn])','dd[data-msw-learn]'
 ].map(x=>'html:not(.msw-learning-enabled) '+x).join(',')+'{display:none!important}';
 document.head.append(style);
 let pending=false,box,notice;
 const channel=typeof BroadcastChannel==='function'?new BroadcastChannel('msw-learning-'+location.pathname):null;
 async function ask(cmd){
   const u=new URL(location.pathname,location.href);
   u.searchParams.set('XHR','1');u.searchParams.set('cmd',cmd);
   const res=await window.MSwitchTransport.request(u,{cache:'no-store',credentials:'same-origin'});
   if(!res.ok)throw Error();
   return res.json();
 }
 function display(on){
   document.documentElement.classList.toggle('msw-learning-enabled',on);
   if(panel&&!on){
     panel.open=false;
     const stats=document.querySelector('#msw-all-debug [data-learning-stats]');
     if(stats)stats.open=false;
   }
   if(box){box.checked=on;box.disabled=false;notice.textContent=on?t.learn_on_msg:t.learn_off_msg}
 }
 async function refresh(){
   if(pending)return;
   pending=true;
   try{
     const data=await ask('jsonlist2 MSwitch_Config MSwitch_Learning');
     const row=data.Results?.find(x=>x.Name==='MSwitch_Config');
     if(!row)throw Error();
     display(row.Readings?.MSwitch_Learning?.Value==='on');
   }catch(e){if(notice)notice.textContent=t.learn_unavailable}
   finally{pending=false}
 }
 if(channel)channel.onmessage=()=>refresh();
 window.addEventListener('pageshow',e=>{if(e.persisted)refresh()});
 if(panel){
   const debug=panel.closest('#msw-all-debug');
   const row=document.createElement('div');
   row.style.cssText='padding:12px;margin:10px 0;border:1px solid var(--msw-border,#aaa);border-radius:8px;display:flex;align-items:center;gap:12px;flex-wrap:wrap';
   const label=document.createElement('label');
   label.style.cssText='display:flex;align-items:center;gap:10px;font-weight:bold;cursor:pointer';
   box=document.createElement('input');box.type='checkbox';box.disabled=true;
   box.style.cssText='width:21px;height:21px;accent-color:var(--msw-accent,#22673b)';
   label.append(box,' '+t.learn_title);
   const help=document.createElement('button');help.type='button';help.textContent='ⓘ';help.title=t.learn_guide;
   help.setAttribute('aria-label',help.title);help.style.cssText='min-height:32px;min-width:32px;cursor:pointer;font-size:21px';
   notice=document.createElement('span');notice.setAttribute('role','status');notice.style.cssText='flex:1 1 270px;line-height:1.45';
   row.append(label,help,notice);
   row.id='msw-learning-switch';
   debug.insertBefore(row,debug.querySelector('[data-safe-current]') || panel);
   box.onchange=async()=>{
      const on=box.checked;
      if(pending){box.checked=!on;return}
      pending=true;box.disabled=true;
      try{
        const mode=on?'on':'off';
        const r=await window.MSwitch_AjaxWrite('set MSwitch_Config diag8Learning switch '+mode,'learning');
        if(+r.ok!==1||r.mode!==mode)throw Error();
        display(on);channel?.postMessage('refresh');
      }catch(e){pending=false;await refresh();notice.textContent=t.learn_unavailable+' '+e.message}
      finally{pending=false}
   };
   const format=host=>{
     const doc=host.shadowRoot?.querySelector('#MSwitch_Config');
     if(!doc||doc.dataset.learnGuide)return;
     doc.dataset.learnGuide='1';
     for(const p of doc.querySelectorAll('p')){
       if(!p.textContent.includes(' ¶ '))continue;
       const block=document.createElement('section');block.id='msw-learning-guide';
       for(const entry of p.textContent.split(' ¶ ')){
         const bits=entry.split(' » ');
         const line=document.createElement('p');
         if(bits.length>1){
            const strong=document.createElement('strong');strong.textContent=bits.shift();
            line.append(strong,document.createElement('br'));
         }
         line.append(bits.join(' » '));line.style.lineHeight='1.55';block.append(line);
       }
       p.replaceWith(block);
     }
   };
   new MutationObserver(records=>{for(const r of records)for(const host of r.addedNodes)if(host.shadowRoot)format(host)})
    .observe(document.body,{childList:true});
   help.onclick=()=>{
     window.MSwitch_Config_OpenCommandref();
     const host=document.body.lastElementChild;format(host);
     host.shadowRoot?.getElementById('msw-learning-guide')?.scrollIntoView({block:'start'});
   };
   const open=()=>{
     if(!panel.open||panel.learningReady||!document.documentElement.classList.contains('msw-learning-enabled'))return;
     import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261229d').then(m=>m.attach(panel)).catch(e=>{panel.querySelector('summary').title=String(e)});
   };
   panel.addEventListener('toggle',open);
 }
 refresh();
})();


// Gemeinsame Vorschau für Einzel- und Gesamtdiagnose. Kein Schreiben im Dialog.
window.MSwitch_CompactFix=async function(device,menu,load,batch){
 const lang=window.MSwitch_UI_Texts||{},t=lang.diag_steps.split('~'),g=lang.diag_group.split('~');
 const title=x=>(x.number?x.number+' · ':'')+(x.code==='CONFIG_IMPORT_TEMPORAER'?lang.diag_import_title:t[({condition:16,delay:17,timer:18,storage:19,group:12,target:12})[x.field]||
 ({DISTRIBUTOR_DOPPELT:22,SNIPPET_DOPPELT:23,ZWEIG_DOPPELT:24,GRUPPE_UNGENUTZT:25,COMMAND_UNKNOWN:26,ARGUMENT_UNKNOWN:27,TIMER_FELD_DOPPELT:18})[x.code]||(x.code?.includes('_ID_')?21:28)]);
 const groups=new Map();
 for(const x of menu){
   const key=JSON.stringify([x.field,x.branch,x.member,x.cmd,x.code,x.id,x.before]);
   if(!groups.has(key))groups.set(key,[]);
   groups.get(key).push(x);
 }
 const entries=[...groups.values()],same=menu.every(x=>x.field==='group'&&x.branch===menu[0].branch);
 const dlg=document.createElement('dialog');
 dlg.setAttribute('aria-label',t[0]+' · '+device);
 dlg.style.cssText='width:min(94vw,570px);max-height:88vh;overflow:auto;box-sizing:border-box;padding:20px;border:1px solid #bbc6af;border-radius:10px;background:#fffff3;color:#20382c;font:15px/1.5 Arial,sans-serif;overflow-wrap:anywhere;box-shadow:0 12px 32px #28352133';
 function el(tag,text,parent=dlg,css=''){
  const node=document.createElement(tag);node.style.cssText=css;node.textContent=text??'';parent.append(node);return node;
 }
 function btn(parent,text,fn,primary=false){
  const b=el('button',text,parent,'cursor:pointer;font:inherit;width:auto;height:auto;white-space:normal;padding:8px 14px;border:1px solid #739675;border-radius:5px;background:'+(primary?'#20673d;color:white':'#fffff6;color:#185735'));
  b.type='button';b.onclick=fn;return b;
 }
 let picked=entries[0],current=picked[0],data,action,item,done,fail;
 const result=new Promise((yes,no)=>{done=yes;fail=no});
 function exit(value){dlg.close();done(value)}
 dlg.onclose=()=>{dlg.remove();done(null)};
 function page(step,topic){
  dlg.replaceChildren();dlg.scrollTop=0;
  el('strong',t[0]+' · '+device,dlg,'color:#216540');
  el('span',step+' / 3',dlg,'float:right;color:#516353');
  el('div',topic,dlg,'font-size:20px;font-weight:bold;border-bottom:1px solid #d9decd;padding-bottom:10px;margin-bottom:12px');
 }
 function nav(back,next,fn){
  const bar=el('div','',dlg,'display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap;margin-top:18px');
  btn(bar,back?t[4]:t[3],back||(()=>exit(null)));
  return btn(bar,next,fn,true);
 }
 function radio(parent,text,active,fn,disabled=false){
  const row=el('label','',parent,'display:flex;align-items:center;gap:10px;padding:11px;border-bottom:1px solid #dfe3d3;cursor:pointer;white-space:normal');
  const r=el('input','',row,'accent-color:#20673d;width:17px;height:17px;flex:none');
  r.type='radio';r.name='msw-compact-action';r.checked=active;r.disabled=disabled;
  if(disabled)row.style.opacity='.55';
  row.append(document.createTextNode(text));
  function paint(){for(const x of parent.children)x.style.background=x.querySelector('input')?.checked?'#e5f2e3':''}
  r.onchange=()=>{paint();fn()};if(active)row.style.background='#e5f2e3';return row;
 }
 function details(label,value){
  const d=el('details','',dlg,'margin-top:12px;color:#415444');el('summary',label,d,'cursor:pointer');el('div',value,d,'white-space:pre-wrap');return d;
 }
 const branch=x=>[x.branch,x.cmd?'CMD'+x.cmd:'',x.id!==''&&x.id!=null?'ID '+x.id:''].filter(Boolean).join(' · ');
 function start(){
  page(1,same?g[0]+' '+menu[0].branch:t[1]);
  if(same)el('b',entries.length+' '+t[entries.length===1?12:11]);
  const search=el('input','',dlg,'box-sizing:border-box;width:100%;padding:8px');search.type='search';search.placeholder=lang.diag_findfix||t[1];search.hidden=entries.length<6;
  const list=el('div','',dlg,'max-height:40vh;overflow:auto');
  const rows=entries.map(a=>{
    const x=a[0],name=x.field==='group'?[x.number,same?'':x.branch,x.member]:[branch(x),title(x)];
    return radio(list,name.filter(Boolean).join(' · '),picked===a,()=>{picked=a;current=a[0];forward.disabled=false});
  });
  const first=data?.plan;
  if(same&&first?.members)details(t[10],first.members.filter(n=>!first.missing.includes(n)).join(', ')||'—');
  const forward=nav(null,t[2],()=>open(current));
  search.oninput=()=>{rows.forEach(row=>row.hidden=!row.textContent.toLowerCase().includes(search.value.toLowerCase()));for(const row of rows)row.style.display=row.hidden?'none':'flex';forward.disabled=rows[entries.indexOf(picked)].hidden};
 }
 async function open(x){
  current=x;page(2,t[33]);
  try{
   data=await load(x);
   if(!dlg.open)return;
   if(!data?.plan||data.plan.pick!==x.pick)throw Error();
   action=null;item=null;choose();
  }catch(e){if(dlg.open){fail(e);dlg.close()}}
 }
 function choose(){
  const p=data.plan,group=p.field==='group',target=group||p.field==='target',choices=data.choices||[];
  page(2,[p.number,group?p.branch+' · '+p.member:branch(p)].filter(Boolean).join(' · ')||title(p));
  el('b',t[6]);const list=el('div');
  if(target){
   const empty=group&&p.members.length===p.missing.length;
   action=action||(group&&p.members.length>1?'remove':choices.length?'replace':group?'':'remove');
   const set=a=>{action=a;sync()};
   radio(list,group?t[7]:t[9],action==='remove',()=>set('remove'),group&&p.members.length===1);
   radio(list,t[8],action==='replace',()=>set('replace'),!choices.length);
   if(group&&p.missing.length>1)radio(list,g[3]+' ('+p.missing.length+')',action==='purge',()=>set('purge'),empty);
   if(empty)el('p',g[10]);if(!choices.length)el('p',g[11]);
   const panel=el('div'),search=el('input','',panel,'width:100%;box-sizing:border-box;padding:8px;margin:6px 0');search.type='search';search.placeholder=g[5];
   const select=el('select','',panel,'width:100%;max-width:100%;padding:6px');select.setAttribute('aria-label',t[45]);
   const note=el('div','',panel);
   const next=nav(start,t[5],review);
   function sync(){panel.hidden=action!=='replace';next.disabled=!action||(!panel.hidden&&!item);note.textContent=+item?.used?t[13]:item?.why||''}
   function filter(){
    select.replaceChildren(new Option(t[45],''));
    choices.forEach((c,i)=>{const label=[+c.preferred?'★':'',c.name,c.alias,c.type,c.room].filter(Boolean).join(' · ');if(label.toLowerCase().includes(search.value.toLowerCase()))select.add(new Option(label,i))});
    select.value=item?String(choices.indexOf(item)):'';sync();if(select.length===1)note.textContent=t[30];
   }
   search.oninput=()=>{item=null;filter()};select.onchange=()=>{item=choices[select.value]||null;sync()};filter();
  }else{
   el('p',p.field==='guided'?window.MSwitch_ReviewText(p):p.field==='storage'?lang.diag_storage_effect:p.field==='timer'?lang.diag_timer_review:t[47]);
   for(const [i,x] of picked.entries())radio(list,(picked.length>1?t[32]+' '+(i+1)+' · ':'')+title(x)+(x.after&&x.code!=='GRUPPE_UNGENUTZT'?' · '+x.after:''),x===current,()=>{current=x});
   nav(start,t[5],async()=>{if(current.pick===data.plan.pick)return review();page(2,t[33]);try{data=await load(current);if(data.plan.pick!==current.pick)throw Error();if(dlg.open)review()}catch(e){fail(e);dlg.close()}});
  }
 }
 function review(){
  const p=data.plan,group=p.field==='group',target=group||p.field==='target',c=action==='replace'?item:null;
  page(3,t[5]);el('b',[p.number,group?p.branch+' · '+p.member:branch(p)].filter(Boolean).join(' · ')||title(p));
  let before=p.before,after=p.after;
  if(group){
   const left=action==='purge'?p.members.filter(x=>!p.missing.includes(x)):p.members.flatMap(x=>x!==p.member?[x]:c?[c.name]:[]);
   if(!left.length)return choose();
   before=p.before;after=p.branch+'->'+left.join(',');
   el('p',action==='purge'?g[3]+' · '+p.missing.join(', '):c?t[44]+' '+c.name:t[7]);
  }else if(target){
   before=p.branch;
   if(c&&!c.newBranch){el('p',t[34]);nav(choose,t[3],()=>exit(null));return}
   after=c?c.newBranch:t[48];
   if(c&&before.split('-AbsCmd').pop()!==after.split('-AbsCmd').pop())el('p',t[49]);
  }else if(p.code==='GRUPPE_UNGENUTZT'){after=t[50]}
  for(const [label,value] of [[g[7],before],[g[8],after]]){
   el('div',label,dlg,'font-weight:bold;margin-top:10px');el('div',value??'—',dlg,'padding:9px;background:'+(label===g[7]?'#f4eee0':'#e5f2e3')+';white-space:pre-wrap');
  }
  if(+c?.used)el('p',t[13]);
  if(data.refs?.length)el('p',t[14]+' · '+data.refs.join(', '));
  if(data.commands)el('p',t[38]+' · '+[0,1].map(i=>'CMD'+(i+1)+' '+data.commands[i]+' '+(data.commands[i+2]||'')).join(' · '));
  if(p.field==='storage')el('p',lang.diag_storage_effect);
  const extra=[p.number,p.testLabel,p.code,p.rule&&t[39]+' '+p.rule,p.confidence!=null&&p.field!=='guided'?t[40]+' '+p.confidence+'/100':'',p.events&&p.events+' Events · '+p.bytes+' B'].filter(Boolean);
  if(extra.length){const d=details(t[46],extra.join('\n'));if(!group&&p.field!=='guided'&&(batch||!target&&p.field!=='storage'))btn(d,t[31],()=>exit({data,reject:true}))}
  el('small',g[13],dlg,'display:block;margin-top:12px');
  nav(choose,g[9],()=>{
   const proof=c?c.proof:action==='purge'?data.purgeProof:data.proof;
   const op=(target?action:'apply')+(batch?' '+proof:'')+(c?' '+c.name:'');
   if(batch&&!proof)return;
   exit({data,op});
  });
 }
 data=menu.initial;start();document.body.append(dlg);dlg.showModal();return result;
};
window.MSwitch_ReviewText=function(plan){
 const texts=window.MSwitch_UI_Texts||{};
 const key=plan.code;
 if(key==='CONFIG_IMPORT_TEMPORAER')return texts.diag_import_help;
 const family=key==='GRUPPE_UNGENUTZT'?'unused':key==='SNIPPET_DOPPELT'?'snippet':
   key==='DISTRIBUTOR_DOPPELT'?'route':key==='TIMER_FELD_DOPPELT'?'time':
   key==='ZWEIG_DOPPELT'?'branch':key.includes('_ID_')?'id':'command';
 return texts['diag_change_'+family]||key;
};

// Tatsächliche Skriptauswertung auf dieser Browserseite; kein Nachladen für Dateistatus.
if(typeof window!=="undefined"){
    window.MSwitch_LoadedAssets=window.MSwitch_LoadedAssets||Object.create(null);
    window.MSwitch_LoadedAssets['MSwitch_Web.js']=Date.now();
}

// Persistente Undo-/Redo-Historie: bestätigte POST-Operation mit geprüftem Stand.
function MSwitch_UndoHistoryOpen(box,open){
    const list=box?.querySelector('.msw-undo-list'),toggle=box?.querySelector('.msw-undo-toggle');
    if(!list||!toggle)return;
    list.hidden=!open;toggle.setAttribute('aria-expanded',String(open));toggle.textContent=toggle.textContent.replace(/[▾▴]$/,open?'▴':'▾');
}
window.MSwitch_UndoToggleHistory=function(button){const box=button.closest('.msw-header-undo'),list=box?.querySelector('.msw-undo-list');if(list)MSwitch_UndoHistoryOpen(box,list.hidden);};
window.MSwitch_UndoReplace=function(root,fresh){
    if(!root||!fresh)return;
    const old=root.querySelector('.msw-header-undo'),next=fresh.querySelector('.msw-header-undo');
    const anchor=root.querySelector('.msw-modern-native-overview')||root.querySelector('.msw-modern-header');
    if(!anchor||anchor.parentElement!==root)return;
    if(!next){old?.remove();return;}
    const open=old?.querySelector('.msw-undo-list')?.hidden===false;
    const copy=document.importNode(next,true);
    old?.remove();anchor.after(copy);MSwitch_UndoHistoryOpen(copy,open);
};
var mswUndoBusy=false,mswUndoRefreshPending=null;
window.MSwitch_UndoMove=async function(button,action){
    const box=button.closest('.msw-header-undo'),root=button.closest('#msw-modern-root');
    if(!box||!root||button.disabled||mswUndoBusy||mswUndoRefreshPending)return;
    const name=root.dataset.mswDevice,token=box.dataset.undoToken,cursor=Number(box.dataset.undoCursor);
    if(!name||!/^[a-f0-9]{64}$/.test(token)||!Number.isInteger(cursor))return;
    if(!['undo','redo','undoReset','undoGoto'].includes(action))return;
    const target=action==='undoGoto'?Number(button.dataset.undoTarget):action==='undoReset'?0:cursor+(action==='undo'?-1:1);
    const total=Number(box.dataset.undoTotal);
    if(!Number.isInteger(target)||target<0||target>total||(action==='undoGoto'&&target===cursor))return;
    if(MSwitch_Section_Conflict()){MSwitch_Section_Wait();return;}
    if(window.MSwitch_Modern_DirtyGroups?.().length){MSwitch_UI_Feedback('msw-section-status','Bitte ungespeicherte Eingaben zuerst speichern oder verwerfen.','warning',8000);return;}
    const prompt=action==='undoGoto'?'Konfigurationsstand '+target+' von '+total+' wiederherstellen?':action==='undoReset'?'Alle Rückwärts- und Vorwärtsschritte für „'+name+'“ endgültig löschen? Die aktuelle Konfiguration bleibt erhalten.':action==='redo'?'Nächsten Konfigurationsstand wiederherstellen?':'Letzte Konfigurationsänderung rückgängig machen?';
    mswUndoBusy=true;
    function note(message,retry){
        const current=root.querySelector('.msw-header-undo'),n=current?.querySelector('.msw-undo-note');if(!n)return;
        n.hidden=false;n.textContent=message;if(retry){const b=document.createElement('button');b.type='button';b.textContent='Ansicht erneut abrufen';b.onclick=retry;n.append(' ',b);}
    }
    const panels=Array.from(root.querySelectorAll('[data-msw-panel]:not([data-msw-panel="diagnosis"])')).map(p=>[p,p.inert]);
    function lock(on){panels.forEach(([p,old])=>p.inert=on||old);}
    function unlock(){lock(false);mswUndoBusy=false;box.removeAttribute('aria-busy');button.disabled=false;}
    async function refresh(verify=true){
        if(!mswUndoRefreshPending&&window.MSwitch_Modern_DirtyGroups?.().length){note("Bitte ungespeicherte Eingaben zuerst speichern.");return;}
        mswUndoBusy=true;lock(true);
        const x=window.scrollX,y=window.scrollY;
        try{
            const url=new URL(location.pathname,location.href);url.searchParams.set('detail',name);
            const response=await window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'});
            if(!response.ok)throw Error('HTTP '+response.status);
            const fresh=new DOMParser().parseFromString(await response.text(),'text/html').getElementById('msw-modern-root');
            const history=fresh?.querySelector('.msw-header-undo');
            if(!history&&!verify&&fresh?.dataset.mswDevice===name){
                root.querySelector('.msw-header-undo')?.remove();mswUndoRefreshPending=null;unlock();
                MSwitch_UI_Feedback('msw-section-status','Undo ist nicht mehr aktiviert.','warning',7000);return;
            }
            if(!history||fresh.dataset.mswDevice!==name||(verify&&(Number(history.dataset.undoCursor)!==target||(action==='undoReset'&&Number(history.dataset.undoTotal)!==0))))throw Error('Neuer Undo-Stand nicht bestätigt');
            window.MSwitch_Modern_RefreshUndoPanels(fresh);
            mswUndoRefreshPending=null;window.scrollTo(x,y);note(!verify?'Ansicht aktualisiert.':action==='undoReset'?'Historie gelöscht.':'Konfiguration wiederhergestellt.');
            unlock();
        }catch(e){mswUndoRefreshPending=refresh;mswUndoBusy=false;
            note('Änderung gespeichert, Ansicht noch nicht aktualisiert: '+String(e.message).slice(0,120),()=>{if(!mswUndoBusy)refresh(false)});}
    }
    try{
        if(!await MSwitch_Dialog.ask(prompt,action==='undoReset'?{titleKey:'dialog_delete',actionKey:'dialog_delete'}:{titleKey:'dialog_undo',actionKey:'dialog_apply'})){unlock();return;}
        if(!box.isConnected||box.dataset.undoToken!==token||MSwitch_Section_Conflict(true)||window.MSwitch_Modern_DirtyGroups?.().length){unlock();return;}
        box.setAttribute('aria-busy','true');button.disabled=true;lock(true);
        MSwitch_LiveEventInvalidate();
        await window.MSwitch_AjaxWrite('set '+name+' '+action+' '+(action==='undoGoto'?target+' ':'')+token,'undo');
        mswUndoRefreshPending=refresh;
        await refresh();
    }catch(e){note('Undo nicht bestätigt: '+String(e.message).slice(0,180),()=>{if(!mswUndoBusy)refresh(false)});unlock();}
};
