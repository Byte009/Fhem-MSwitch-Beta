// MSwitch_AssetBuild='20270102b8035'
// MSwitch_Wizard.js
// Autor:Byte09
// #########################

   window.addEventListener("error", fehlerbehandlung);
    function fehlerbehandlung (errorEvent) {
      var fehler = "Fehlermeldung:\n" + errorEvent.message + "\n" + errorEvent.filename + "\n" + errorEvent.lineno;
      zeigeFehler(fehler);
      errorEvent.preventDefault();
    }

    function zeigeFehler(meldung) {
      if(window.MSwitch_Dialog) MSwitch_Dialog.notice(meldung,{titleKey:'dialog_error',tone:'danger'}); else console.error(meldung);
    }
 
	var version = '8.0.13';
	var jump="nojump";
	const Devices = [];
	const WIZARDVARS = [];
	const ATTRS = [];
	const GROUPS = [];
	const GROUPSCMD = [];
	var defineddevices= new Array;
	var PREASSIGMENT ="";
	var result= 0; // wird für waittimer in templates gebraucht
    var template;
	var nosave =0;
	var monitorid = "eventcontrol";
	var info = '';
	var logging ='off';
	var observer;
	var target;
	var lastevent;
	var sets = new Object();
	var style ="style='display:none'";
//var o =[];
	var configstart = [
	'#V Version',
	'#VS V6.3',
	'#S .First_init -> done',
	'#S .Trigger_off -> no_trigger',
	'#S .Trigger_cmd_off -> no_trigger',
	'#S .Trigger_device -> no_trigger',
	'#S .Trigger_log -> off',
	'#S .Trigger_on -> no_trigger',
	'#S .Trigger_cmd_on -> no_trigger',
	'#S .Trigger_condition -> ',
	'#S .V_Check -> V6.3',
	'#S .Device_Events -> no_trigger',
	'#S .Device_Affected -> no_device',
	'#S .Trigger_time_1 -> ',
	'#S .Trigger_time_2 -> ',
	'#S .Trigger_time_3 -> ',
	'#S .Trigger_time_4 -> ',
	'#S .Trigger_time_5 -> ',
	'#A MSwitch_Debug -> 0',
	'#A MSwitch_Delete_Delays -> 0',
	'#A MSwitch_Eventhistory -> 0',
	'#A MSwitch_Safemode -> 1',
	'#A MSwitch_Lock_Quickedit -> 1',
	'#A MSwitch_Help -> 0',
	'#A room -> MSwitch_Devices',
	'#A MSwitch_Extensions -> 0',
	'#A MSwitch_Ignore_Types -> notify allowed at watchdog doif fhem2fhem telnet FileLog readingsGroup FHEMWEB autocreate eventtypes readingsproxy svg cul',
	'#A MSwitch_Mode -> Notify',
	'#A MSwitch_Expert -> 0',
	'#A MSwitch_Include_Devicecmds -> 1'];
	

	var configtemplate = [
	'#V Version',
	'#VS V6.3',
	'#S .First_init -> done',
	'#S .Trigger_off -> no_trigger',
	'#S .Trigger_cmd_off -> no_trigger',
	'#S .Trigger_device -> no_trigger',
	'#S .Trigger_log -> off',
	'#S .Trigger_on -> no_trigger',
	'#S .Trigger_cmd_on -> no_trigger',
	'#S .Trigger_condition -> ',
	'#S .V_Check -> V6.3',
	'#S .Device_Events -> no_trigger',
	'#S .Device_Affected -> no_device',
	'#S .Trigger_time_1 -> ',
	'#S .Trigger_time_2 -> ',
	'#S .Trigger_time_3 -> ',
	'#S .Trigger_time_4 -> ',
	'#S .Trigger_time_5 -> ',
	'#S .Device_Affected_Details_new -> '];

    // V6.3: zentrale Wizard-Zeile mit allen 23 Feldern. Index 19 bleibt reserviert.
    function MSwitch_Wizard_Row(name) {
        return [name,'no_action','no_action','','','delay1','delay1','00:00:00','00:00:00',
            '','','undefined','undefined','1','0','','0','0','1','0','0','',''];
    }
    function MSwitch_Wizard_FreeRow(cmdstring) {
        var row=MSwitch_Wizard_Row('FreeCmd-AbsCmd1');
        row[1]='undefined'; row[2]='cmd'; row[3]=cmdstring;
        return '#S .Device_Affected_Details_new -> '+row.join('#[NF]');
    }
    var emptydevice = MSwitch_Wizard_Row('').map(function(v,i){return i?'#[NF]'+v:v;});

//####################################################################################################
// init eventmonitor

// Konfiguration des Observers: alles melden - Änderungen an Daten, Kindelementen und Attributen
	var config = { attributes: true, childList: true, characterData: true };
// test observer
// zu überwachende Zielnode (target) auswählen
	target = document.querySelector('div[informid="'+devicename+'-EVENTCONF"]');
 
// eine Instanz des Observers erzeugen
	observer = new MutationObserver(function(mutations) {
	mutations.forEach(function(mutation) {
	var test = $( "div[informId='"+devicename+"-EVENTCONF']" ).text();
	
	if (document.getElementById('bank12').value == "pause")
	{
		return;
	}
	
	if (document.getElementById('bank12').value == "clear")
	{
		document.getElementById('bank12').value="";

		o=[];
	}
	
	var names = test.split(" ");
	
	var i = 0;
	var len =  names.length;
	for (i; i<len; i++)
	
		{
	var test =  names[i];
	
	document.getElementById('bank6').value=test;
	if(o[test]){continue;}
	var event = test.split(':');
	var newevent =  event[1]+':'+event[2]
	document.getElementById('bank7').value=event[0];
	document.getElementById('bank8').value=event[0];
		
	if ( event[0] != document.getElementById('bank1').value && document.getElementById('bank1').value != "all_events")
		{
			document.getElementById('bank4').value=document.getElementById('bank1').value;
			document.getElementById('bank2').value=event[0];
			continue;
		}
	if (logging == 'off')
		{ 
			continue;
		}
		
	if ( document.getElementById('bank1').value == "all_events")
		{	
		
		newevent =event[0]+':'+newevent;
		
		}
	lastevent=newevent;
	o[test] = test;		
	// eintrag in dropdown und fenster ausblenden
	newselect = $('<option value="'+newevent+'">'+newevent+'</option>');
	$(newselect).appendTo('#6step');

	// umwandlung des objekts in standartarray
	var a3 = Object.keys(o).map(function (k) { return o[k];})
	// array umdrehen
	a3.reverse();
	$( '#'+monitorid ).text( '' );
	var i;
	for (i = 0; i < 30; i++) 
		{
		if (a3[i])
			{
			var newselect = $('<option value=\"'+a3[i]+'\">'+a3[i]+'</option>');
			$(newselect).appendTo('#'+monitorid ); 
			}
		} 
		}
  });    
});

//####################################################################################################

function eventmonitorstop(){
	if (observer){
		MSwitch_WizardWrite('notifyset',"no_trigger");
		observer.disconnect();
	}	
	return;
}

function eventmonitorstart(){
	//alert("monitor start");
	inhalt1= document.getElementById('bank1').value;
	MSwitch_WizardWrite('notifyset',inhalt1);
	var newselect = $('<option value="Event wählen">Event wählen:</option>');
	$(newselect).appendTo('#6step');
	observer.observe(target, config);
	return;
}

function clearmonitor(){
document.getElementById('eventcontrol1').innerHTML=""; 
document.getElementById('bank12').value="clear";
}

function playmonitor(){
document.getElementById('bank12').value="";
}

function pausemonitor(){
document.getElementById('bank12').value="pause";
return;
}

function closeall(){
		logging ='off';
		o = new Object();
		eventmonitorstop()
		document.getElementById('monitor').style.display='none';
		return;
}
	
// hauptfenster wählen
function conf(typ,but){
	eventmonitorstop()
	closeall();
	document.getElementById('help').innerHTML = '';	
	document.getElementById('importAT').style.display='none';
	document.getElementById('importNOTIFY').style.display='none';
	document.getElementById('importCONFIG').style.display='none';
	document.getElementById('importWIZARD').style.display='none';
	document.getElementById('importTemplate').style.display='none';
	document.getElementById('config').style.backgroundColor='';
	document.getElementById('importat').style.backgroundColor='';
	document.getElementById('importnotify').style.backgroundColor='';
	document.getElementById('importTEMPLATE').style.backgroundColor='';
	document.getElementById('empty').style.display='none';
	document.getElementById(typ).style.display='block';
	document.getElementById(but).style.backgroundColor='#ffb900';
	document.getElementById('showtemplate').style.display='none';

	if (but == 'config'){
		// neustart wizard
		startconfig();
	}
	
	if (but == 'importat'){
	// neustart wizard
	startimportat();
	}
	
	if (but == 'importnotify'){
	// neustart wizard
	startimportnotify();
	}
	
	return;
}	
	
function start1(name){
	eventmonitorstop();
	// this code will run after all other $(document).ready() scripts
    // have completely finished, AND all page elements are fully loaded.
	$( ".makeSelect" ).text( "" );
	$( "[class='makeTable wide readings']" ).hide();
	$( "[class='makeTable wide internals']" ).hide();
	$( "[class='makeTable wide attributes']" ).hide();
	$( "[class=\"detLink iconFor\"]" ).hide();
	$( "[class=\"detLink rawDef\"]" ).hide();
	$( "[class=\"detLink devSpecHelp\"]" ).hide();
	$( "[class=\"detLink showDSI\"]" ).text( "" );
	r3 = $('<a href=\"javascript: reset()\">Reset this device ('+name+')</a>');
	$(r3).appendTo('[class=\"detLink showDSI\"]');
	document.getElementById('mode').innerHTML += '<br>Wizard Version:'+version+'<br>Info:'+info;
	document.getElementById('mode').innerHTML += '<small><br>Templatefiles: '+templatefile;
		
		// fülle configfenster

	document.getElementById('importAT').style.display='none';
	document.getElementById('importNOTIFY').style.display='none';
	document.getElementById('importCONFIG').style.display='none';
	document.getElementById('importWIZARD').style.display='none';
	document.getElementById('importTemplate').style.display='none';
	document.getElementById('empty').style.display='none';
	document.getElementById('help').innerHTML ="";
	document.getElementById('config').style.backgroundColor='';
	document.getElementById('importat').style.backgroundColor='';
	document.getElementById('importnotify').style.backgroundColor='';
	document.getElementById('importTEMPLATE').style.backgroundColor='';
	setTimeout(function() {

}, 50);


// Presentation enhancement only; failure must not block template startup.
try{MSwitch_templateHelpInit();}catch(e){console.warn('MSwitch Template-Hilfe:',e);}
{
    const picker=document.getElementById('templatefile');
    const page=document.getElementById('msw-import-frame-card')||document.getElementById('msw-import-card');
    if(picker && (!page || page.dataset.selection==='wizard')) {
        MSwitch_fetchTemplate('01_inhalt.txt',function(text){
            if(!picker.isConnected) return;
            if(!text) {
                picker.add(new Option('Externe Vorlagen nicht verfügbar','',false,false));
                picker.options[picker.options.length-1].disabled=true;
                return;
            }
            const anchor=picker.options[1]||null;
            for(const line of text.split(/\r?\n/)){
                const key=line.split(/[.|]/)[0];
                if(/^[A-Za-z0-9_-]+$/.test(key) && !Array.from(picker.options).some(o=>o.value===key))
                    picker.insertBefore(new Option(key,key),anchor);
            }
        });
    }
}

}

function reset() {
	var nm = devicename;
	var  def = nm+' reset_device checked';
	location = location.pathname+'?detail='+devicename+'&cmd=set '+window.MSwitchTransport.append(def);
	return;
	}
	
	
	
	

function fillconfig(name){
	
	//alert(name);
	
	var showconf='';
	configstart[0] = '#V '+mVersion;
	conflines =  configstart.length ;
	for (i = 0; i < conflines; i++) 
		{
			showconf = showconf+configstart[i]+'\n';
		}
	document.getElementById(name).innerHTML = showconf;
	}


function checkaktformat(arg){

	inhalt = document.getElementById(arg).value;
	var modus = "";
	var newmodus = "";
	
    treffer = inhalt.match(/[A-Zg-z]/g);
	if (treffer!=null)
	{
		document.getElementById('convert').value="Konvertiere zu HEX";
		document.getElementById('saveconf1').value="Konfiguration speichern (nur im HEx-Format möglich)";
		document.getElementById('saveconf1').disabled = true;
		document.getElementById('saveconf1').style.background='#888888';
	}
	else
	{
		document.getElementById('convert').value="Konvertiere zu STRING";
		document.getElementById('saveconf1').value="Konfiguration speichern";
		document.getElementById('saveconf1').disabled = false;
		document.getElementById('saveconf1').style.background='';
	}
	return; 
}


function checkformat(arg){
	//alert('checkformat');
	inhalt = document.getElementById(arg).value;
	
	var modus = "";
	var newmodus = "";

treffer = inhalt.match(/[A-Zg-z]/g);

	if (treffer!=null)
	{
	modus="string";
	newmodus="hex";
	document.getElementById('convert').value="Konvertiere zu STRING";
	document.getElementById('saveconf1').value="Konfiguration speichern";
	
	document.getElementById('saveconf1').disabled = false;
	document.getElementById('saveconf1').style.background='';
	newinhalt = str2hex(inhalt);
	}
	else
	{
	modus = "hex";
	newmodus="string";
	
	document.getElementById('convert').value="Konvertiere zu HEX";
	document.getElementById('saveconf1').value="Konfiguration speichern (nur im HEx-Format möglich)";
	
	document.getElementById('saveconf1').disabled = true;
	document.getElementById('saveconf1').style.background='#888888';
	newinhalt = hext2str(inhalt);	
	}

	document.getElementById(arg).value=newinhalt;
	return;
}


	function str2hex(arg){

	var result = "";
    for (i=0; i<arg.length; i++) {
        hex = arg.charCodeAt(i).toString(16);
        result += ("0"+hex).slice(-2)+" ";
    }
	
/* 	
2021.10.23 17:32:50 0:ä Ã¤ -> c3 a4 
2021.10.23 17:32:50 0:ö Ã¤ -> c3 b6 
2021.10.23 17:32:50 0:ü Ã¤ -> c3 bc 
2021.10.24 06:03:46 0:Ä Ã„ -> c3 84   c4
2021.10.24 06:03:46 0:Ö Ã– -> c3 96   d6
2021.10.24 06:03:46 0:Ü Ãœ -> c3 9c   dc
2021.10.24 06:03:46 0:ß ÃŸ -> c3 9f    df*/   

	result = result.replace(/e4/g,'c3 a4');
	result = result.replace(/f6/g,'c3 b6');
	result = result.replace(/fc/g,'c3 bc');
	result = result.replace(/c4/g,'c3 84');
	result = result.replace(/d6/g,'c3 96');
	result = result.replace(/dc/g,'c3 9c');
	result = result.replace(/df/g,'c3 9f');
	result = result.replace(/ /g,'');

return result;
}


function hext2str(arg){
	
	var j;
    var hexes = arg.match(/.{1,2}/g) || [];
    var result = "";
    for(j = 0; j<hexes.length; j++) {
        result += String.fromCharCode(parseInt(hexes[j], 16));
    }
	return result;
}


function saveconfig(name,mode){
	if (mode == 'wizard'){
	// makeconfig();
	}
	conf = document.getElementById(name).value;
	var nm = devicename;
	var def = nm+' saveconfig '+encodeURIComponent(conf);
	location = location.pathname+'?detail='+devicename+'&cmd=set '+window.MSwitchTransport.append(def);
	return;
}

function devicelist(id,name,script,flag){
	ret="";
	
	if (script == "no_script"){
		ret = '<select id =\"'+id+'\" name=\"'+name+'\" >';
	}
	else{
		ret = '<select id =\"'+id+'\" name=\"'+name+'\" onchange=\"javascript: '+script+'(this.value,id,name)\">';
	}
	// erstelle geräteliste'+id+'+name+'
	count =0;
	ret +='<option value=\"select\">bitte wählen:</option>';
	if (flag == '1' || flag =="3"){
		ret +='<option value=\"free\">freie Befehlseingabe</option>';
	}
	
	if (flag == '2'){
		ret +='<option value=\'all_events\'>GLOBAL</option>';
	}
	
	for (i=count; i<(len); i++)
		{
		if (flag == '1'){
			ret +='<option value='+i+'>'+devices[i]+'</option>';
			}
		else{
			
			ret +='<option value='+devices[i]+'>'+devices[i]+'</option>';
			}
		}
			
		var test = GROUPS.length ;
		for (i=count; i<test; i++)
		{

			ret +='<option value='+GROUPS[i]+'>'+GROUPS[i]+' (MSwitch Gruppe)</option>';
		} 
	ret +='</select>';
	return ret;
}

// ############################

function devicelistmultiple(id,name){
	ret="";
	ret = '<select style="width: 50em;" size="10" multiple id =\"'+id+'\" name=\"'+name+'\" onchange=\"javascript: takeselected(id,name)\">';
	count =0;
	for (i=count; i<len; i++)
		{
		ret +='<option value='+devices[i]+'>'+devices[i]+'</option>';
		}
	ret +='</select>';
	return ret;	
}




function devicelistone(id,name){
	ret="";
	ret = '<select style="width: 50em;" size="10" id =\"'+id+'\" name=\"'+name+'\" onchange=\"javascript: takeselected(id,name)\">';
	count =0;
	for (i=count; i<len; i++)
		{
		ret +='<option value='+devices[i]+'>'+devices[i]+'</option>';
		}
	ret +='</select>';
	return ret;	
}



/// #######################

function takeselected(id,name){
	var values = $('#'+id).val();
	document.getElementById('input').value = values;
	return;
}

/// #######################

function takeselectedmultiple(id,name){
	var values = $('#'+id).val();
	var values1 = values.join("|");
	document.getElementById('input').value = values1;
	return;
}

//#####################

function attrlist(id,name,attr){
ret="";
attrset = (ownattr[attr]).split(",");
if (attrset == "textField-long"){
ret += '<textarea id =\"'+id+'\" name=\"'+name+'\" cols="40" rows="4"></textarea>';
}else if(attrset == ""){	
ret += '<input id =\"'+id+'\" name=\"'+name+'\" value=\"\">';
}else{
ret += '<select id =\"'+id+'\" name=\"'+name+'\" >';
	var anzahl = attrset.length;
	for (i=0; i<anzahl; i++)
		{
		ret +='<option value='+attrset[i]+'>'+attrset[i]+'</option>';
		}
ret +='</select>';
}
return ret;
}

function startconfig(){
	var html='<table><tr><td style=\"text-align: center; vertical-align: middle;\">';
	html+='<textarea onpaste=\"setTimeout(function() {checkaktformat(\'rawconfig3\');}, 0);\" id=\"rawconfig3\" style=\"width: 950px; height: 600px\"></textarea>';
	//html+='<textarea id=\"rawconfig4\" style=\"width: 950px; height: 600px\"></textarea>';
	html+='</td>';
	html+='</tr>';
	html+='<tr><td style=\"text-align: center; vertical-align: middle;\">';
	// html+='<input name=\"\" id=\"\" type=\"button\" value=\"test\" onclick=\"javascript: checkaktformat(\'rawconfig3\')\"\">';
	html+='<input name=\"convert\" id=\"convert\" type=\"button\" value=\"Konvertiere zu HEX\" onclick=\"javascript: checkformat(\'rawconfig3\')\"\">';
	html+='&nbsp;';
	html+='<input style=\"background: #888888;\" disabled name=\"saveconf\" id=\"saveconf1\" type=\"button\" value=\"Konfiguration speichern (nur im HEX-Format möglich)\" onclick=\"javascript: saveconfig(\'rawconfig3\')\"\">';
	html+='</td>';
	html+='</tr>';
	html+='</table>';
	document.getElementById('importCONFIG').innerHTML = html;
	document.getElementById('help').innerHTML = 'Hier können MSwitch_Konfigurationsdateien eingespielt werden. Dieses sollte nur von erfahrenen Usern genutzt werden. Es findet keine Prüfung auf Fehler statt und fehlerhafte Dateien können Fhem zum Absturz bringen.<br>Die vorgegebene Datei entspricht einem unkonfigurierten MSwitch';
	fillconfig('rawconfig3');
	return;
}

function startimportat(){
	script = 'setat';
	ret = '<select id =\"\" name=\"\" onchange=\"javascript: '+script+'(this.value)\">';
	ret +='<option value=\"empty\">bitte zu importierendes AT wählen</option>';
	count =0;
	var len = at.length;
	for (i=count; i<len; i++)
		{
			ret +='<option value='+at[i]+'>'+at[i]+'</option>';
		}	 
	ret +='</select>';
	var html='';
	html+='<table border=\"0\">';
	html+='<tr><td style=\"vertical-align: top;\">';
	html+='<table border=\"0\">';
	html+='<tr><td colspan=\"3\">';
	html+='';
	html+='</td></tr>';
	html+='<tr><td style=\"text-align: center;\">';
	html+=ret;
	html+='<br><br><input disabled name=\"\" id=\"sat\" type=\"button\" value=\"importiere dieses AT\" onclick=\"javascript: saveat()\"\">';
	html+='</td>';
	html+='<td>';
	html+='<table border=\"0\">';
	html+='<tr>'
	html+='<td>Comand: </td>';
	html+='<td>';
	html+='<textarea id ="def" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Timespec: </td>';
	html+='<td>';
	html+='<textarea id ="defcmd" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Steuerflag </td>';
	html+='<td>';
	html+='<textarea id ="deftspec" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>defflag </td>';
	html+='<td>';
	html+='<textarea id ="defflag" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Triggertime: </td>';
	html+='<td>';
	html+='<textarea id ="trigtime" cols="40" rows="2"></textarea>';	
	html+='</td></tr>';
	html+='</table>';
	html+='</td>';
	html+='</tr>';
	html+='<tr><td colspan=\"3\" style=\"text-align: center; vertical-align: middle;\">';
	html+='</td>';
	html+='</tr>';
	html+='</table>';
	html+='</td>';
	html+='<td>';
	html+='<textarea disabled id=\'rawconfig1\' style=\'width: 450px; height: 600px\'></textarea>';
	html+='</td>';
	html+='</tr>';
	html+='</table>';
	
	document.getElementById('help').innerHTML = 'Es können nur periodisch wiederkehrende ATs importiert werden und nur diese werden zur Auswahl angeboten. Mswitch ist für einmalige Ats ungeeignet. Bei importiertem At berücksichtigt MSwitch keine Sekundenangaben.<br>Es ist darauf zu achten , das nach dem Import sowohl das AT, als auch das MSwitch aktiv sind und eines der beiden deaktiviert werden sollte.';
	document.getElementById('importAT').innerHTML = html;
	document.getElementById('sat').style.backgroundColor='#ff0000';
	fillconfig('rawconfig1');
	return;
}

function setat(name){
	if (name == "empty"){
		document.getElementById('sat').disabled = true;
		document.getElementById('def').value='';
		document.getElementById('defcmd').value='';
		document.getElementById('deftspec').value='';
		document.getElementById('defflag').value='';
		document.getElementById('trigtime').value='';
		document.getElementById('sat').style.backgroundColor='#ff0000';
		return;
	}
	window.MSwitchTransport.command(FW_root+'?cmd=set '+devicename+' loadat '+name+' &XHR=1', function(data){setat1(data)})
}

	
function setat1(name){	
atarray= name.split("\[TRENNER\]");
	document.getElementById('sat').style.backgroundColor='';
	document.getElementById('sat').disabled = false;
	document.getElementById('def').value=atarray[0];
	document.getElementById('defcmd').value=atarray[1];
	document.getElementById('deftspec').value=atarray[2];
	defflag = atarray[0].substr(0,1);
	document.getElementById('defflag').value=defflag;
	document.getElementById('trigtime').value=atarray[3];
	return;
}

function saveat(){
	var cmdstring = document.getElementById('defcmd').value;
	cmdstring = cmdstring.replace(/\n/g,'#[nl]');
	cmdstring = cmdstring.replace(/ /g,'#[sp]');
	
	/*cmdstring = cmdstring.replace(/:/g,'#[dp]');
	cmdstring = cmdstring.replace(/;/g,'#[se]');
	cmdstring = cmdstring.replace(/\t/g,'#[tab]');
	cmdstring = cmdstring.replace(/\\/g,'#[bs]');
	cmdstring = cmdstring.replace(/,/g,'#[ko]');
	cmdstring = cmdstring.replace(/\|/g,'#[wa]');
	cmdstring = cmdstring.replace(/\|/g,'#[wa]');
	
	*/
	
	configstart[12] ='#S .Device_Affected -> FreeCmd-AbsCmd1';
    var newcmdline = MSwitch_Wizard_FreeRow(cmdstring);

	configstart[29]=newcmdline;
	
	if (document.getElementById('defflag').value == "*")
	{
		string = document.getElementById('deftspec').value;
		//string = string.replace(/:/gi,"#[dp]");
		configstart[15] ='#S .Trigger_time_3 -> TIME='+ string;
	}
	
	if (document.getElementById('defflag').value == "+")
	{
		string = document.getElementById('deftspec').value;
		string = 'REPEAT='+string+'*00:01-23:59';
		//string = string.replace(/:/gi,"#[dp]");
		configstart[15] ='#S .Trigger_time_3 ->'+ string;
	}
	
	fillconfig('rawconfig1');
	inhalt=document.getElementById('rawconfig1').value;
	inhalthex= str2hex(inhalt);
	document.getElementById('rawconfig1').value=inhalthex;
	saveconfig('rawconfig1');
	return;
}


function startimportnotify(){
	script = 'setnotify';
	ret = '<select id =\"\" name=\"\" onchange=\"javascript: '+script+'(this.value)\">';
	ret +='<option value=\"empty\">bitte zu importierendes NOTIFY wählen</option>';
	count =0;
	len = notify.length;
	for (i=count; i<len; i++)
		{
			ret +='<option value='+notify[i]+'>'+notify[i]+'</option>';
		}
	ret +='</select>';
	var html='';
	html+='<table border=\"0\">';
	html+='<tr><td style=\"vertical-align: top;\">';
	html+='<table border=\"0\">';
	html+='<tr><td colspan=\"3\">';
	html+='</td></tr>';
	html+='<tr><td style=\"text-align: center;\">';
	html+=ret;
	html+='<br><br><input disabled name=\"\" id=\"not\" type=\"button\" value=\"import this NOTIFY\" onclick=\"javascript: savenot()\"\">';
	html+='</td>';
	html+='<td>';
	html+='<table border=\"0\">';
	html+='<tr>'
	html+='<td>Definition: </td>';
	html+='<td>';
	html+='<textarea id ="defnotify" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Comand: </td>';
	html+='<td>';
	html+='<textarea id ="comandnotify" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Trigger-Device: </td>';
	html+='<td>';
	html+='<textarea id ="trigdev" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Trigger-Event: </td>';
	html+='<td>';
	html+='<textarea id ="trigevent" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Control: </td>';
	html+='<td>';
	html+='<textarea id ="globaltest" cols="40" rows="2"></textarea>';	
	html+='</td></tr>';
	html+='<tr>'
	html+='<td>Control: </td>';
	html+='<td>';
	html+='<textarea id ="notifytest" cols="40" rows="2"></textarea>';
	html+='</td></tr>';
	html+='</table>';
	html+='</td>';
	html+='</tr>';
	html+='<tr><td colspan=\"3\" style=\"text-align: center; vertical-align: middle;\">';
	html+='</td>';
	html+='</tr>';
	html+='</table>';
	html+='</td>';
	html+='<td>';
	html+='<textarea disabled id=\'rawconfig2\' style=\'width: 450px; height: 600px\'></textarea>';
	html+='</td>';
	html+='</tr>';
	html+='</table>';
	document.getElementById('help').innerHTML = 'Es ist darauf zu achten, das nach dem Import sowohl das Notify, als auch das MSwitch aktiv sind und eines der beiden deaktiviert werden sollte.';
	document.getElementById('importNOTIFY').innerHTML = html;
	document.getElementById('not').style.backgroundColor='#ff0000';
	fillconfig('rawconfig2');
	return;
}


function setnotify(name){
		document.getElementById('not').disabled = true;
		document.getElementById('not').style.backgroundColor='#ff0000';
		document.getElementById('defnotify').value='';
		document.getElementById('comandnotify').value='';
		document.getElementById('trigdev').value='';
		document.getElementById('trigevent').value='';	
		document.getElementById('globaltest').value='';	
		document.getElementById('notifytest').value='';	
	
	if (name == "empty"){
		return;
		}
		window.MSwitchTransport.command(FW_root+'?cmd=set '+devicename+' loadnotify '+name+' &XHR=1', function(data){setnotify1(data)})
}
	
	
function setnotify1(name){
	document.getElementById('not').style.backgroundColor='';
	document.getElementById('not').disabled = false;
	document.getElementById('defnotify').value=name;
	var first =  name.indexOf(" ");
	var laenge = name.length;
	var cmd = name.substring(first+1,laenge);
	document.getElementById('comandnotify').value=cmd;
	var trigger = name.substring(0,first);

	var mapp = trigger.match(/^(\()(.*)(\))/);
	if (mapp!=null && mapp.length!=0)
		{	
		trigger=mapp[0];
		// voll globales triggern
		// im cmd eventausdrücke auf mswitchausdrücke mappen !!!
		trigger = trigger.replace(/:\./g,':.*');
		trigger = "\"\$EVENT\" =~m/"+trigger+"/";
		document.getElementById('globaltest').value=trigger;
		document.getElementById('trigevent').value=".*";
		document.getElementById('trigdev').value="all_events";
		return;
		}
	
	var mapp1 = trigger.match(/(.*):(.*:.*)/);
	
	
	
	if (mapp1!=null && mapp1.length!=0)
		{	
		var tdevice = mapp1[1];
		var tevent = mapp1[2];
		tevent = tevent.replace(/:\./g,':');
		document.getElementById('trigdev').value=tdevice;
		document.getElementById('trigevent').value=tevent;
		return;	
		}
		else
		{
		var mapp2 = trigger.match(/(.*):(.*)/);
		var tdevice = mapp2[1];
		var tevent = mapp2[2];
		tevent = tevent.replace(/:\./g,':');
		document.getElementById('trigdev').value=tdevice;
		document.getElementById('trigevent').value=tevent;
		}
	return;	
}


function savenot(){
	var cmdstring = document.getElementById('comandnotify').value;
	//return;
	// funktionsfähige ersetzung für detailübertragung
	cmdstring = cmdstring.replace(/\n/g,'#[nl]');
	cmdstring = cmdstring.replace(/ /g,'#[sp]');
	
	
	
	/*
	cmdstring = cmdstring.replace(/:/g,'#[dp]');
	cmdstring = cmdstring.replace(/;/g,'#[se]');
	cmdstring = cmdstring.replace(/\t/g,'#[tab]');
	cmdstring = cmdstring.replace(/\\/g,'#[bs]');
	cmdstring = cmdstring.replace(/,/g,'#[ko]');
	cmdstring = cmdstring.replace(/\|/g,'#[wa]');
	cmdstring = cmdstring.replace(/\|/g,'#[wa]');
	*/
	
	
	
	// hier notify to mswitch mappen
	// EVENT - EVTPART3
	// NAME
	//
	cmdstring = cmdstring.replace(/\$NAME/g,'$NAME');
	cmdstring = cmdstring.replace(/\$EVENT/g,'$EVTPART3');
	
	document.getElementById('notifytest').value=cmdstring;
	configstart[12] ='#S .Device_Affected -> FreeCmd-AbsCmd1';
    var newcmdline = MSwitch_Wizard_FreeRow(cmdstring);
	configstart[29]=newcmdline;
	configstart[5] ='#S .Trigger_device -> '+ document.getElementById('trigdev').value;
	
	var testevent = document.getElementById('trigevent').value.indexOf(":")
	if (testevent == -1 && document.getElementById('trigdev').value != 'global' && document.getElementById('trigevent').value != '.*')
	{
		configstart[8] ='#S .Trigger_cmd_on -> state:'+ document.getElementById('trigevent').value;
	}
	else{
		configstart[8] ='#S .Trigger_cmd_on -> '+ document.getElementById('trigevent').value;
	}
	
	if (document.getElementById('trigdev').value =="all_events")
	{
		configstart[26] ='#A MSwitch_Expert -> 1';
		configstart[9] ='#S .Trigger_condition -> '+document.getElementById('globaltest').value;
		configstart[28] ='#S .Trigger_Whitelist -> NAME!='+devicename;
	}
	
	fillconfig('rawconfig2');
	// hexumwandlung
	inhalt=document.getElementById('rawconfig2').value;
	
	
	//alert(inhalt);
	inhalthex= str2hex(inhalt);
	document.getElementById('rawconfig2').value=inhalthex;
	//return;
	saveconfig('rawconfig2');
	return;
}


function decode(){
	var second = document.getElementById('decode1').value;
	second = second.replace(/\n/g,'#[nl]');
	second = second.replace(/:/g,'#[dp]');
	second = second.replace(/;/g,'#[se]');
	second = second.replace(/ /g,'#[sp]');
	second = second.replace(/\t/g,'#[tab]');
	second = second.replace(/\\/g,'#[bs]');
	second = second.replace(/,/g,'#[ko]');
	second = second.replace(/\|/g,'#[wa]');
	second = second.replace(/\|/g,'#[wa]');
	second = second.replace(/'/g,'#[st]');
	document.getElementById('decode1').value = second;
	return;
}

// #################

function encode(){
	var second = document.getElementById('decode1').value;
	second = second.replace(/#\[nl\]/g,'\n');
	 second = second.replace(/#\[dp\]/g,':');
	 second = second.replace(/#\[se\]/g,';');
	 second = second.replace(/#\[sp\]/g,' ');
	 second = second.replace(/#\[tab\]/g,'\t');
	 second = second.replace(/#\[bs\]/g,'\\');
	 second = second.replace(/#\[ko\]/g,',');
	 second = second.replace(/#\[wa\]/g,'|');
	 second = second.replace(/#\[st\]/g,'\'');
	document.getElementById('decode1').value = second;
	return;
}

// #################
function showkode(){
	if (document.getElementById('decode').style.display == "none"){
	document.getElementById('decode').style.display='block';
	}
	else
	{
		document.getElementById('decode').style.display='none';
	}
	return;
}
// #################

function toggletemplate(){
	if (document.getElementById('empty').style.display == "none"){
	document.getElementById('empty').style.display='block';
	document.getElementById('showtemplate').value="verberge Template";
	}
	else
	{
		document.getElementById('showtemplate').value="zeige Template";
		document.getElementById('empty').style.display='none';
	}
	return;
}

// TEMPLATE BELOW
//templatesteuerung
// #################

async function savetemplate (){
	var tosave = document.getElementById('emptyarea').value;
	var templatename = document.getElementById('templatename').value;
	tosave = tosave.replace(/\n/g,'[EOL]'); // !!!
	tosave = tosave.replace(/;/g,'[SE]');
	tosave = tosave.replace(/ /g,'[SP]');
	tosave = tosave.replace(/#/g,'[RA]');
	tosave = tosave.replace(/\+/g,'[PL]');
	tosave = tosave.replace(/"/g,'[AN]');
	tosave = tosave.replace(/&/g,'[AND]');
	templatename = templatename.replace(/local\//g,'');
	if(!window.MSwitch_AjaxWrite){alert('MSwitch JS/Perl - Ctrl+F5');return;}
    if(savetemplate.busy)return;
    savetemplate.busy=true;
    try{await window.MSwitch_AjaxWrite('set '+devicename+' savetemplate '+templatename+' '+tosave,'template');}
    catch(e){return;}finally{savetemplate.busy=false;}
    var newname = "local / "+templatename;
	var newinhalt = "local/"+templatename;
	var targ = document.getElementById('templatefile');
	var found = "notfound";
	
  for (i = 0; i < targ.options.length; i++)
	{
		if (targ.options[i].value == newinhalt )
		{
			found = "found";
			targ.options[i].selected = true;	
		}
	}
	
	if (found == "notfound")
	{
	var number = targ.options.length;
	var option = new Option(newname, newinhalt);
    targ.options[number] = option;
	targ.options[number].selected = true;
	}


	return ;
}

// #################

function MSwitch_fetchTemplate(file, done) {
    const device = devicename;
    let finished = false;
    const finish = value => {
        if (finished) return;
        finished = true;
        clearTimeout(timeout);
        if(device === devicename) done(value);
    };
    const timeout = setTimeout(()=>finish(null), 12000);
    function poll() {
        if(finished) return;
        window.MSwitchTransport.command(FW_root+'?cmd=set '+device+' template '+file+'&XHR=1', function(data){
            const status=String(data||'').trim();
            if(status==='MSW_TEMPLATE_WAIT') return setTimeout(poll,400);
            finish(status==='MSW_TEMPLATE_ERROR' || !status ? null : data);
        });
    }
    poll();
}
function loadtemplate(){
    loadtemplate.request=(loadtemplate.request||0)+1;

	document.getElementById('help').innerHTML = '';	
	document.getElementById('importAT').style.display='none';
	document.getElementById('importNOTIFY').style.display='none';
	document.getElementById('importCONFIG').style.display='none';
	document.getElementById('importWIZARD').style.display='none';
	document.getElementById('importTemplate').style.display='block';
	document.getElementById('config').style.backgroundColor='';
	document.getElementById('importat').style.backgroundColor='';
	document.getElementById('importnotify').style.backgroundColor='';
	document.getElementById('importTEMPLATE').style.backgroundColor='#ffb900';
	document.getElementById('showtemplate').value="zeige Template";
	defineddevices.length = 0;
	for (elem in INQ) {
		delete INQ[elem];
		}
	var html = '<table width="100%">';
	html += '<tr>'
	html += '<td width ="100%" id="importTemplate1" valign=top ></td>';
	html += '<td id="importTemplate2" style=\'display: none;\'>';
	html+='Configfile:<br><textarea disabled id=\"rawconfig10\" style=\"width: 400px; height: 400px\"></textarea>';
	html += '</td>';
	html += '</tr>';
	html += '</table>';
	document.getElementById('importTemplate').innerHTML = html;
	var file = document.getElementById('templatefile').value;
	document.getElementById('bank5').value='';
	document.getElementById('templatename').value=file;
	nosave=0;
	if (file == "empty_template")
	{
		document.getElementById('empty').style.display='block';
		var cookie = getCookieValue("Mswitch_template");
		if (cookie != "")
		{
			var Wert = cookie;  
			Wert=Wert.split("\[TRENNER\]");
			Wert=Wert.join("\n");
			document.getElementById('emptyarea').value=Wert;
			FW_okDialog("Templatedaten wurden aus letztem bearbeitetem Template wieder hergestellt");
		}

		document.getElementById('showtemplate').style.display='none';
		document.getElementById('execbutton').value="Template ausführen";
		nosave=1;
		return;
	}
	
	document.getElementById('empty').style.display='none';
	document.getElementById('showtemplate').style.display='block';
	file+=".txt";
    const request = loadtemplate.request;
    MSwitch_fetchTemplate(file, function(data) {
        if(request !== loadtemplate.request || document.getElementById('templatefile')?.value+'.txt' !== file) return;
        if(!data) return FW_okDialog('Vorlage konnte nicht geladen werden. Bitte erneut versuchen.');
        filltemplate(data);
    });
	return;
}


// #################
function getCookieValue(a) {
   const b = document.cookie.match('(^|;)\\s*' + a + '\\s*=\\s*([^;]+)');
   return b ? b.pop() : '';
}

// #################
function filltemplate(data){

document.getElementById('emptyarea').value=data;
document.getElementById('execbutton').value="Template neu starten";
	starttemplate(data);
}

// mainloop aller lines
// #################

function schreibespeicher(aktline)
{
	if (aktline.length == "0")
		{
		return;
		}
	var inhalt = document.getElementById('bank5').value;
	inhalt = aktline+"\n"+inhalt;
	document.getElementById('bank5').value=inhalt;
	return;
}

// #################

function saveempty(){
	
	
	console.debug("saveempty");
	
	conf = document.getElementById('rawconfig10').value;
	conf = conf.replace(/#\[sp\]/g,' ').replace(/#\[se\]/g,';').replace(/#\[dp\]/g,':').replace(/#\[bs\]/g,'\\').replace(/#\[ko\]/g,',').replace(/#\[wa\]/g,'|').replace(/#\[st\]/g,"'");
	conf = str2hex(changevar(conf));
	var nm = devicename;
	var def = nm+' saveconfig '+encodeURIComponent(conf);
	location = location.pathname+'?detail='+devicename+'&cmd=set '+window.MSwitchTransport.append(def);
	return;
}

// #################

function execempty(){
	if (nosave =="1"){
	var jetzt = new Date();
	var Verfall = 1000 * 60 * 60 *12;
	var Auszeit = new Date(jetzt.getTime() + Verfall);
	var Wert = document.getElementById('emptyarea').value.split("\n");;
	Wert=Wert.join("[TRENNER]");
	document.cookie = "Mswitch_template" + "=" + Wert + "; expires=" + Auszeit.toGMTString() + ";";
	}
	data = document.getElementById('emptyarea').value;
	for (elem in INQ) {
		delete INQ[elem];
}
defineddevices.length = 0;
	document.getElementById('rawconfig10').value = configtemplate.join("\n");
	document.getElementById('bank5').value='';
	starttemplate(data);
	return;
}

// #################

function starttemplate(template){
	closeall();	
	if (jump == "nojump")
	{
	}
	
	if (document.getElementById('rawconfig10').value =="")
	{
	document.getElementById('rawconfig10').value = configtemplate.join("\n");
	}
	
	var tmplsatz = template.split("\n");
	var len= tmplsatz.length;
	
	for (lines=0; lines<len; lines++){
		if (jump != "nojump")
		{
			
			if (tmplsatz[lines] != jump)
			{
				tmplsatz[lines]="# abgearbeitet";
	            newtemplate = tmplsatz.join("\n");
				continue;
			}
			else{
				jump = "nojump";
			}
		}
	
		if (tmplsatz[lines].match(/^#/))
		{
			continue;
		}
		
	var aktline = tmplsatz[lines];

	schreibespeicher(aktline);
	tmplsatz[lines]="# abgearbeitet";
	newtemplate = tmplsatz.join("\n");
	
    var check = testline(aktline,newtemplate);
	
	if ( check == "jump" )
	{
	data = document.getElementById('emptyarea').value;
	starttemplate(data);
	break;
	}
	
	if ( check == "stop" )
	{
	break;
	}

	tmplsatz[lines]="# abgearbeitet";
	execcmd(aktline); // durchreichung von set befehlen
	}
	
	if (len <= lines)
	{
		if (nosave =="0"){
		var out ="Configfile wurde erstellt !  .... wird gespeichert .....";
		}
		else{
		var out ="Configfile wurde erstellt.<br><input type='button' value='MSwitch erstellen' onclick='javascript: saveempty()'>";
		}
	document.getElementById('importTemplate1').innerHTML = out;
	conf = document.getElementById('rawconfig10').value;

	if (nosave =="1"){
	// cookie setzen
	var jetzt = new Date();
	var Verfall = 1000 * 60 * 60 *12;
	var Auszeit = new Date(jetzt.getTime() + Verfall);
	var Wert = document.getElementById('emptyarea').value.split("\n");;
	Wert=Wert.join("[TRENNER]");
	document.cookie = "Mswitch_template" + "=" + Wert + "; expires=" + Auszeit.toGMTString() + ";";
	//
	}

	if (nosave =="0"){
		
		
		
	/* 		
	$test =~ s/#\[dp\]/:/g;
	$test =~ s/#\[pt\]/./g;
    $test =~ s/#\[ti\]/~/g;
    $test =~ s/#\[se\]/;/g;
    $test =~ s/#\[dp\]/:/g;
    $test =~ s/\(DAYS\)/|/g;
    $test =~ s/#\[ko\]/,/g;     #neu
    $test =~ s/#\[bs\]/\\/g; 
		
		 */
		
/* 		
 	conf = conf.replace(/#\[nl\]/g,'\n');
	
	conf = conf.replace(/#\[tab\]/g,'\t'); */
	conf = conf.replace(/#\[sp\]/g,' ');
	conf = conf.replace(/#\[se\]/g,';');	
	conf = conf.replace(/#\[dp\]/g,':');
	conf = conf.replace(/#\[bs\]/g,'\\');
	conf = conf.replace(/#\[ko\]/g,',');
	conf = conf.replace(/#\[wa\]/g,'|');
	conf = conf.replace(/#\[st\]/g,'\'');
		 
		
		
		
		//alert("change");
		
		
		
		
		document.getElementById('rawconfig10').value=conf;
		conf= str2hex(changevar(conf));
		var nm = devicename;
		var def = nm+' saveconfig '+conf;
		
		
		//alert("save");
		//return;
		
		location = location.pathname+'?detail='+devicename+'&cmd=set '+window.MSwitchTransport.append(def);
		}
	}
	return;	
}

// #################
// MAINLOOP
// #################


function testline(line,newtemplate){
	
	
	var cmdsatz = line.split(">>");
	if (cmdsatz[0] == "" || cmdsatz[0] == " " ){return;}
	if (cmdsatz[0] != "IF" && cmdsatz[0] != "INCSELECT" && cmdsatz[0] != "MSwitch_Device_Groups" && cmdsatz[0] != "VARDEC" &&  cmdsatz[0] != "VARINC" && cmdsatz[0] != "DEBUG" && cmdsatz[0] != "MINIMAL" && cmdsatz[0] != "GOTO" && cmdsatz[0] != "TEXT" && cmdsatz[0] != "EXIT" && cmdsatz[0] != "PREASSIGMENT" && cmdsatz[0] != "VAREVENT" &&  cmdsatz[0] != "VARREADING" &&  cmdsatz[0] != "VARSET" && cmdsatz[0] != "VARADD" && cmdsatz[0] != "VARDEVICES" && cmdsatz[0] != "VARASK" && cmdsatz[0] != "REPEAT" && cmdsatz[0] != "EVENT" && cmdsatz[0] != "ASK" && cmdsatz[0] != "OPT" && cmdsatz[0] != "ATTR" && cmdsatz[0] != "SET" && cmdsatz[0] != "SELECT" && cmdsatz[0] != "INQ"  ){

		if (INQ[cmdsatz[0]]== "1")
		{
		cmdsatz.shift(); 	
		}
		else{
		return;
		}
}


if (cmdsatz[0] == "SET"){
	
	//alert(cmdsatz[0]+ " - "+cmdsatz[1]);
}

// 

if (cmdsatz[0] == "IF"){	
bedingung = changevar(cmdsatz[1]);
document.getElementById('bank10').value=cmdsatz[1];
document.getElementById('bank11').value ="0";
var string = "result = 0; if ("+bedingung+"){result = 1};document.getElementById('bank11').value=result;";
eval(string);
result = document.getElementById('bank11').value;

if (result == "1")
{
	cmdsatz.shift ();
	cmdsatz.shift ();
}
else
{
return;
}
}


if (cmdsatz[0] == "TEXT"){
	var out ="";
	out+=changevar(cmdsatz[1]);
	out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setTEXTok(\""+"\")'>";
	document.getElementById('importTemplate1').innerHTML = out;
return "stop";
}

// DEBUG
if (cmdsatz[0] == "MINIMAL")
{
	if (String(cmdsatz[1]) !== String(MSDATAVERSIONDIGIT))
	{
	out="<br>Aufgrund eines Versionskonfliktes kann dieses Template nicht ausgeführt werden.<br>Nur Vorlagen für die aktuelle Datenstruktur verwenden.";
	out+="<br>Geforderte Strukturversion: V" + cmdsatz[1];
	out+="<br>vorhandene Strukturversion: V" + MSDATAVERSIONDIGIT;
	document.getElementById('importTemplate1').innerHTML = out;
	return "stop";
	} 
	return;
}

// DEBUG
if (cmdsatz[0] == "DEBUG")
{
	if (cmdsatz[1] =="on"){
	document.getElementById('speicherbank').style.display='block';
	document.getElementById('speicherbank1').style.display='block';
	document.getElementById('speicherbank2').style.display='block';
	document.getElementById('importTemplate2').style.display='block';
	}
	if (cmdsatz[1] =="off"){
	document.getElementById('speicherbank').style.display='none';
	document.getElementById('speicherbank1').style.display='none';
	document.getElementById('speicherbank2').style.display='none';
	document.getElementById('importTemplate2').style.display='none';
	}
	return;
}

// EXIT
if (cmdsatz[0] == "EXIT")
{
	lines = 10000; 
	return;
}

// GOTO
if (cmdsatz[0] == "GOTO")
{
	jump = cmdsatz[1];
	return "jump";;
}

// map select aus set bei bedarf  MSwitch_Device_Groups
if (cmdsatz[0] == "SELECT")
	{
		if (( cmdsatz[1] == "comand_cmd1" || cmdsatz[1] == "comand_cmd2" ) && document.getElementById('bank1').value == "FreeCmd"){
		cmdsatz[0] ="ASK";	 
		} 
}

// INQ
if (cmdsatz[0] == "INQ"){
	 text = cmdsatz[4];
	 benenner = cmdsatz[3];
	 setINQ(text,cmdsatz[1],cmdsatz[2],benenner,newtemplate);
	 return "stop";
}


if (cmdsatz[0] == "INCSELECT"){
	 text = cmdsatz[3];
	 setINQSELECT(text,cmdsatz[1],cmdsatz[2],newtemplate);
	 return "stop";
}


if (cmdsatz[0] == "REPEAT"){
	 text = cmdsatz[2];
	 anzahl = cmdsatz[1];
	 setREPEAT(text,anzahl,newtemplate);
	 return "stop";
}

// PREASSIGMENT
if (cmdsatz[0] == "PREASSIGMENT"){
	PREASSIGMENT=changevar(cmdsatz[1]);
}

	if (cmdsatz[0] == 'MSwitch_Device_Groups')
	{
		inhalt1 = changevar(cmdsatz[1]);
		var newcmd  = "ATTR>>SET>>MSwitch_Device_Groups>>"+inhalt1;
		inhalt1 = inhalt1.replace(/#\[nl\]/g,'[nl]');
		window.MSwitchTransport.command(FW_root+'?cmd=set '+devicename+' groupreload '+inhalt1+' &XHR=1', function(data){renewdevices(data,newtemplate,newcmd)})
	return "stop";
	}


// VARINC

if (cmdsatz[0] == "VARINC"){
	oldvar=WIZARDVARS[cmdsatz[1]];
	oldvar++;
	WIZARDVARS[cmdsatz[1]]=oldvar;
	return;
}

if (cmdsatz[0] == "VARDEC"){
	oldvar=WIZARDVARS[cmdsatz[1]];
	oldvar--;
	WIZARDVARS[cmdsatz[1]]=oldvar;
	return;
}

// VAREVENT>>VARNAME>>VARTEXT

if (cmdsatz[0] == "VAREVENT"){
	var testvar = cmdsatz[1].match(/^\$.*/);
	if (testvar!=null && testvar.length!=0)
	{
				var toset = cmdsatz[1];
				var text = cmdsatz[2];
				eventinputvar(text,toset,newtemplate,typ);
				return "stop";
	}
		else{
	zeigeFehler('Variablen müssen mit einem einleitenden $ deklariert werden.');
	}
}

// VAREVENT>>VARNAME>>VARTEXT
if (cmdsatz[0] == "VARREADING"){
	var testvar = cmdsatz[1].match(/^\$.*/);
	inhalt1 = changevar(cmdsatz[2]);
	//alert(testvar);
	
	if (testvar!=null && testvar.length!=0)
	{
		var toset = cmdsatz[1];
		var text = cmdsatz[3];
			
		document.getElementById('bank4').value=toset;	
		document.getElementById('bank7').value=text;			
		document.getElementById('bank8').value=newtemplate;		
		window.MSwitchTransport.command(FW_root+'?cmd=set '+devicename+' loadreadings '+inhalt1+' &XHR=1', function(data){VARREADINGS(data)})
		return "stop";
	}
	else
	{
	zeigeFehler('Variablen müssen mit einem einleitenden $ deklariert werden.');
	}
}

// VARASK>>VARNAME>>VARTEXT
if (cmdsatz[0] == "VARASK"){
	var testvar = cmdsatz[1].match(/^\$.*/);
	if (testvar!=null && testvar.length!=0)
	{
		text = cmdsatz[2];
		varname = cmdsatz[1];
		setVAR(text,varname,newtemplate);
		return "stop";
	}
		else{
	zeigeFehler('Variablen müssen mit einem einleitenden $ deklariert werden.');
	}
}

// VARSET>>VARNAME>>VARINHALT
if (cmdsatz[0] == "VARSET"){
	var testvar = cmdsatz[1].match(/^\$.*/);
	if (testvar!=null && testvar.length!=0)
	{
		newvar=changevar(cmdsatz[2]);
		WIZARDVARS[cmdsatz[1]] = newvar;
	}
		else{
	zeigeFehler('Variablen müssen mit einem einleitenden $ deklariert werden.');
	}
}

// VARADD


// VARDEVICES>>VARNAME>>VARTEXT
if (cmdsatz[0] == "VARDEVICES"){
	var testvar = cmdsatz[1].match(/^\$.*/);
	if (testvar!=null && testvar.length!=0)
	{
		text = cmdsatz[2];
		varname = cmdsatz[1];
		setVARDEVICES(text,varname,newtemplate);
		return "stop";
	}
		else{
	zeigeFehler('Variablen müssen mit einem einleitenden $ deklariert werden.');
	}
} 


if (cmdsatz[0] == "VARDEVICE"){
	var testvar = cmdsatz[1].match(/^\$.*/);
	if (testvar!=null && testvar.length!=0)
	{
		text = cmdsatz[2];
		varname = cmdsatz[1];
		setVARDEVICE(text,varname,newtemplate);
		return "stop";
	}
		else{
	zeigeFehler('Variablen müssen mit einem einleitenden $ deklariert werden.');
	}
} 



var typ="";
if (cmdsatz[0] == "ATTR")
{
	typ="A";
	cmdsatz.shift(); 
	}
	else
	{
	typ="S";
	}
		var befehl = cmdsatz[0];
		if (befehl == "ASK"){
			var toset = cmdsatz[1];
			var text = cmdsatz[2];
			freeinput(text,toset,newtemplate,typ);
			return "stop";
		}
		
		if (befehl == "EVENT"){
			var toset = cmdsatz[1];
			var text = cmdsatz[2];
			eventinput(text,toset,newtemplate,typ);
			return "stop";
		}
		
		if (befehl == "OPT"){
			var toset = cmdsatz[1];
			var options = cmdsatz[2];
			var text = cmdsatz[3];
			optioninput(text,toset,options,newtemplate,typ);
			return "stop";
		}

		if (befehl == "SELECT"){
		
			var toset = cmdsatz[1];
			var text = cmdsatz[2];
			selectinput(text,toset,newtemplate,typ);
			return "stop";
		}
	
		if (befehl == "SET"){
		var befehl =cmdsatz.join(">>");
		if (typ =="A"){
			befehl="ATTR>>"+befehl;
			}
		execcmd(befehl);
		starttemplate(newtemplate);
		return "stop";
		}
return "go";
}

// #################

function VARREADINGS(readings){
	var out ="";
	readings = readings.substr(0, readings.length - 1);
	ret="";
	ret+=document.getElementById('bank7').value;
	ret=changevar(ret);
	ret+="<br>&nbsp;<br>";
	ret+= '<select id =\"readings\" name=\"readings\" >';
	newreadings = readings.split("\[|\]");
	ret +='<option value=\"select\">bitte wählen:</option>';
	for (i = 0; i < newreadings.length; i++) 
	{
	ret +='<option value=\''+newreadings[i]+'\'>'+newreadings[i]+'</option>';	
	}
	ret +='</select>';
	ret+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setVARREADINGok(\"\")'>";
	ret+="<br>&nbsp;<br>&nbsp;<br>";
	ret+="<input id='newtemplate' type='text' value='"+document.getElementById('bank8').value+"' "+style+">";
	document.getElementById('importTemplate1').innerHTML = ret;
	
return;
}

function setVARREADINGok(input){
varname = document.getElementById('bank4').value;
WIZARDVARS[varname] = document.getElementById('readings').value
newtemplate = document.getElementById('bank8').value;
starttemplate(newtemplate);
return;
}


function setVARDEVICES(text,varname,newtemplate){
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
selectlist = devicelistmultiple('selectlist','name')
out+=selectlist;
out+="<br>&nbsp;<br><input id='input' type='text' value='"+PREASSIGMENT+"' size='100'>";
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setVARok(\""+varname+"\")'>";
out+="<br>&nbsp;<br>&nbsp;<br>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}


function setVARDEVICE(text,varname,newtemplate){
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
selectlist = devicelistone('selectlist','name')
out+=selectlist;
out+="<br>&nbsp;<br><input id='input' type='text' value='"+PREASSIGMENT+"' size='100'>";
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setVARok(\""+varname+"\")'>";
out+="<br>&nbsp;<br>&nbsp;<br>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}




// #################
function setVAR(text,varname,newtemplate){
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
out+="<input id='input' type='text' value='"+PREASSIGMENT+"' size='100'><br>&nbsp;<br>";
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setVARok(\""+varname+"\")'>";
out+="<br>&nbsp;<br>&nbsp;<br>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}

// ###########################################

function setVARok(input){
WIZARDVARS[varname] = document.getElementById('input').value
starttemplate(newtemplate);
return;
}

// ###########################################

function setTEXTok(input){
starttemplate(newtemplate);
return;
}

// ###########################################

function setREPEAT(text,anzahl,newtemplate){
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
out+="<fieldset>";
out+="<input type=\"radio\" id=\"REPEAT1\" name=\"radio\" value=\"0\">";
out+="<label for=\"REPEAT1\"> ja</label><br> ";
out+="<input type=\"radio\" id=\"REPEAT2\" name=\"radio\" value=\"1\">";
out+="<label for=\"REPEAT2\"> nein</label><br> ";	
out+="</fieldset>";		
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setREPEATok(\""+anzahl+"\")'>";
out+="<br>&nbsp;<br>&nbsp;<br>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}

// #################

function setREPEATok(anzahl)
{
var radios = document.getElementsByName('radio');
var value;
for (var i = 0; i < radios.length; i++) {
    if (radios[i].type === 'radio' && radios[i].checked) {
        value = radios[i].value;   
    }
}
var template = document.getElementById('newtemplate').value;
if (value =="0"){
	var alllastlines = document.getElementById('bank5').value.split("\n");
	for (var i = 0; i < anzahl; i++) {
		newtemplate=alllastlines[i]+"\n"+newtemplate;
	}
}
starttemplate(newtemplate);
return;
}


// #################

function setINQSELECT(text,inq,inq1,newtemplate){
var ret ="";
ret+=text;
ret+="<br>&nbsp;<br>";
ret+= '<select id=\"INQCSELECT\" name=\"'+name+'\" >';
	var count =0;
	var names = inq.split(",");
	var options = inq1.split(",");
	var len =  names.length;
for (i=count; i<len; i++)
	
		{
			ret +='<option value='+names[i]+'>'+options[i]+'</option>';
		}
	ret +='</select>';
	ret+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setINCSELECTok()'>";
	ret+="<br>&nbsp;<br>&nbsp;<br>";
	ret+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
	document.getElementById('importTemplate1').innerHTML = ret;
	return ;
}

// #################

function setINCSELECTok()
{
var inhalt = document.getElementById('INQCSELECT').value;
var value;
var template = document.getElementById('newtemplate').value;
INQ[inhalt]  = "1";
starttemplate(newtemplate);
return;
}

// #################

function setINQ(text,inq,inq1,benenner,newtemplate){
var names = benenner.split(",");
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
out+="<fieldset>";
out+="<input type=\"radio\" id=\"INQ1\" name=\"radio\" value=\"0\">";
out+="<label for=\"INQ1\"> "+names[0]+"</label><br> ";
out+="<input type=\"radio\" id=\"INQ2\" name=\"radio\" value=\"1\">";
out+="<label for=\"INQ2\"> "+names[1]+"</label><br> ";	
out+="</fieldset>";		
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: setINQok(\""+inq+"\",\""+inq1+"\")'>";
out+="<br>&nbsp;<br>&nbsp;<br>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}

// #################

function setINQok(toset1,toset2)
{
var radios = document.getElementsByName('radio');
var value;
for (var i = 0; i < radios.length; i++) {
    if (radios[i].type === 'radio' && radios[i].checked) {
        // get value, set checked flag or do whatever you need to
        value = radios[i].value;   	
    }
}
var template = document.getElementById('newtemplate').value;
if (value =="0"){
	INQ[toset1]  = "1";
}
if (value =="1"){
	INQ[toset2]  = "1";
}
starttemplate(newtemplate);
return;
}

// #################

function eventinput(text,toset,newtemplate,typ){
monitorid ="eventcontrol1";
logging="on";
inhalt1= document.getElementById('bank1').value;
MSwitch_WizardWrite('notifyset',inhalt1);
observer.observe(target, config);
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
out+="<select multiple style=\"width: 40em;\" size=\"5\" id =\"eventcontrol1\" onchange=\"javascript: takeselectedmultiple(id,name)\"></select>";
out+="<br>&nbsp;<input type='button' value='||' onclick='javascript: pausemonitor()'>";
out+="&nbsp;<input type='button' value='>' onclick='javascript: playmonitor()'>";
out+="&nbsp;<input type='button' value='clear' onclick='javascript: clearmonitor()'>";
//out+="&nbsp;Filter: <input id='filter' type='text' value='' size='10'>";
out+="<br>&nbsp;<br><input id='input' type='text' value='"+PREASSIGMENT+"' size='100'>";
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: eventinputok(\""+toset+"\",\""+typ+"\")'>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}
// #################


function eventinputvar(text,toset,newtemplate,typ){
monitorid ="eventcontrol1";
logging="on";
inhalt1= document.getElementById('bank1').value;
MSwitch_WizardWrite('notifyset',inhalt1);


observer.observe(target, config);
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
out+="<select multiple style=\"width: 40em;\" size=\"5\" id =\"eventcontrol1\" onchange=\"javascript: takeselectedmultiple(id,name)\"></select>";
out+="<br>&nbsp;<input type='button' value='||' onclick='javascript: eventmonitorstop()'>";
out+="&nbsp;<input type='button' value='>' onclick='javascript: eventmonitorstart()'>";
out+="&nbsp;<input type='button' value='clear' onclick='javascript: clearmonitor()'>";
//out+="&nbsp;Filter: <input id='filter' type='text' value='' size='10'>";
out+="<br>&nbsp;<br><input id='input' type='text' value='"+PREASSIGMENT+"'size='100'>";
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: eventinputvarok(\""+toset+"\",\""+typ+"\")'>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}

// #################

function eventinputvarok(toset,typ)
{
monitorid ="eventcontrol";
logging="off";
eventmonitorstop();
var event = document.getElementById('input').value.split(":");
if ( document.getElementById('bank1').value != "all_events")
		{	
event.shift();
		}
var befehl = event.join(":");
WIZARDVARS[toset] = befehl;
starttemplate(newtemplate);
return;
}

// #################

function eventinputok(toset,typ)
{
monitorid ="eventcontrol";
logging="off";
eventmonitorstop();
var event = document.getElementById('input').value.split(":");
var befehl = "SET>>"+toset+">>"+event.join(":");
execcmd(befehl);
starttemplate(newtemplate);
return;
}

// #################

function freeinput(text,toset,newtemplate,typ){
var ret = "<input id='input' type='text' value='"+PREASSIGMENT+"' size='100'><br>&nbsp;<br>";
	if( document.getElementById('bank1').value == "FreeCmd" && (toset =="comand_cmd1" || toset =="comand_cmd2"))
	{
		ret = '<textarea id ="input" cols="40" rows="4"></textarea><br>&nbsp;<br>';
	}
	
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
out+=ret;
out+=" <input type='button' value='weiter' onclick='javascript: freeinputok(\""+toset+"\",\""+typ+"\")'>";
out+="<br>&nbsp;<br>&nbsp;<br>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;
}

// #################

function freeinputok(toset,typ)
{
var befehl = "SET>>"+toset+">>"+document.getElementById('input').value;
	if (typ =="A"){
		befehl="ATTR>>"+befehl;
	}
execcmd(befehl);
starttemplate(newtemplate);
return;
}

// #################

function optioninput(text,toset,options,newtemplate,typ){
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";
out+="<fieldset>";
var mapp = options.match(/(.*)\{(.*)\}/);
if (mapp!=null && mapp.length!=0)
	{	
	var optionssatz = mapp[1].split(",");
	var mapsatz= mapp[2].split(",");
	}
else{
	var optionssatz = options.split(",");
	var mapsatz = optionssatz;
	}
	var len= optionssatz.length;
	for (i=0; i<len; i++){
	out+="<input type=\"radio\" id=\"ID"+i+"\" name=\"radio\" value=\""+optionssatz[i]+"\">";
	out+="<label for=\"ID"+i+"\"> "+mapsatz[i]+"</label><br> ";
	}
	out+="</fieldset>";		
	out+="<br><input type='button' value='weiter' onclick='javascript: optioninputok(\""+toset+"\",\""+typ+"\")'>";
	out+="<br>&nbsp;<br>&nbsp;<br>";
	out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
	document.getElementById('importTemplate1').innerHTML = out;
	return;
}

// #################

function optioninputok(toset,typ)
{
var radios = document.getElementsByName('radio');
var value;
for (var i = 0; i < radios.length; i++) {
    if (radios[i].type === 'radio' && radios[i].checked) {
        value = radios[i].value;   
    }
}
var befehl = "SET>>"+toset+">>"+value;
if (typ =="A"){
	befehl="ATTR>>"+befehl;
}
var template = document.getElementById('newtemplate').value;
execcmd(befehl);
starttemplate(newtemplate);
return;
}

// #################

function cmdselect(text,toset,newtemplate,typ){
var devicetocmd = document.getElementById('bank1').value
var number = devices.indexOf(devicetocmd);
if ( number >-1)
{
seloptions = makecmdhashtemp(cmds[number]);	
}
else {
	number = GROUPS.indexOf(devicetocmd);
	seloptions = makecmdhashtemp(GROUPSCMD[number]);
}
return seloptions+"<span id=\"setcmd1temp\"></span>";
}

// #################

function cmdselectok(toset,typ)
{
	var befehlfirst = "";
	var befehlsecond = "";
	befehlfirst = document.getElementById('comand').value;
	if( $("#comand1").length > 0 ) {
	befehlsecond = document.getElementById('comand1').value;
	}
var befehl = "SET>>"+toset+">>"+befehlfirst+" "+befehlsecond;
var template = document.getElementById('newtemplate').value;
execcmd(befehl);
starttemplate(newtemplate);
return;
}

// #################

function selectinput(text,toset,newtemplate,typ){
var out ="";
out+=text;
out=changevar(out);
out+="<br>&nbsp;<br>";

	if (typ =="S")
	{
		if(toset == "Device_to_switch")
		{
			selectlist = devicelist('selectlist','name','no_script',3)
		}
		else if(toset == "comand_cmd1" || toset == "comand_cmd2")
		{
			// ##############################
			selectlist =cmdselect(text,toset,newtemplate,typ)
			out+=selectlist;
			out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: cmdselectok(\""+toset+"\",\""+typ+"\")'>";
			out+="<br>&nbsp;<br>&nbsp;<br>";
			out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
			document.getElementById('importTemplate1').innerHTML = out;
			return;
			
			
			// ###############################
		}
		else
		{
			selectlist = devicelist('selectlist','name','no_script',2)
		}
	}
	else// typ = A
	{
	selectlist = attrlist('selectlist','name',toset)	
	}

out+=selectlist;
out+="<br>&nbsp;<br><input type='button' value='weiter' onclick='javascript: selectinputok(\""+toset+"\",\""+typ+"\")'>";
out+="<br>&nbsp;<br>&nbsp;<br>";
out+="<input id='newtemplate' type='text' value='"+newtemplate+"' "+style+">";
document.getElementById('importTemplate1').innerHTML = out;
return;

}

// #################

function selectinputok(toset,typ)
{
var befehl = "SET>>"+toset+">>"+document.getElementById('selectlist').value;
if (typ =="A"){
	befehl="ATTR>>"+befehl;
}
var template = document.getElementById('newtemplate').value;
execcmd(befehl);
starttemplate(newtemplate);
return;
}
// #################
function execcmd(befehl)
{
var cmdsatz = befehl.split(">>");
if (cmdsatz[0] == "ATTR"){
	typa="A";
	cmdsatz.shift(); 
}
else{
typa="S";
}

	var befehl = cmdsatz[1];
	var typ = cmdsatz[0];
	var inhalt = cmdsatz[2];
	var arg = cmdsatz[3];

	if (befehl == "INFO"){
	inhalt = changevar(inhalt);
	document.getElementById('help').innerHTML = inhalt;
	return;
	}
	var configuration=document.getElementById('rawconfig10').value;
	configuration = configuration.split("\n");
	conflenght = configuration.length;

if (typa == "A" ){
	
	if (inhalt != "")
	{
	inhalt1 = changevar(inhalt);
	newattr = "#A "+befehl+" -> "+inhalt1;
	var newconfig =configuration.join("\n");
	ATTRS[befehl] = inhalt1;	
	newconfig=newconfig+"\n"+newattr;
	}
	document.getElementById('rawconfig10').value = newconfig;
	return;
	}
	
//###############################

	if (befehl == "Trigger_device"){
	var newinhalt= 	changevar(inhalt)
	if (newinhalt =="GLOBAL")
	{ 
	configuration[5] = "#S .Trigger_device -> all_events";
	document.getElementById('bank1').value = 'all_events';
	}else
	{
		configuration[5] = "#S .Trigger_device -> "+newinhalt;
		document.getElementById('bank1').value = newinhalt;
	}
	}

	if (befehl == "Trigger_Whitelist"){
	var newinhalt= 	changevar(inhalt)
	MSwitch_WizardWrite('whitelist',newinhalt);
	configuration[conflenght] = "#S .Trigger_Whitelist -> "+newinhalt;
	}
	
// comand_READING
	if (befehl == "READING" ){
	var newarg= 	changevar(arg)
	newattr = "#S "+inhalt+" -> "+newarg;
	configuration[conflenght] = newattr;
	}
	
	//time_on1
	if (befehl == "Time_on"){
	inhalt = inhalt.replace(/:/gi,"#[dp]");
	configuration[13] = "#S .Trigger_time_1 -> "+inhalt;
	
	}
	
	//time_off 2
	if (befehl == "Time_off"){
	inhalt = inhalt.replace(/:/gi,"#[dp]");
	configuration[14] = "#S .Trigger_time_2 -> "+inhalt;
	
	}
	
	// Time_cmd 1 3
	if (befehl == "Time_cmd1"){
	inhalt = inhalt.replace(/:/gi,"#[dp]");
	configuration[15] = "#S .Trigger_time_3 -> "+inhalt;
	}
	
	// Time_cmd2 4
	if (befehl == "Time_cmd2"){
	inhalt = inhalt.replace(/:/gi,"#[dp]");
	configuration[16] = "#S .Trigger_time_4 -> "+inhalt;
	}
	
	// Trigger_condition
 	if (befehl == "Trigger_condition"){
	configuration[9] = "#S .Trigger_condition -> "+inhalt;
	} 
	
// Trigger_on
 	if (befehl == "MSwitch_on"){
	inhalt= 	changevar(inhalt)
	configuration[7] = "#S .Trigger_on -> "+inhalt;
	} 
	
// Trigger_off
 	if (befehl == "MSwitch_off"){
		inhalt= 	changevar(inhalt)
	configuration[3] = "#S .Trigger_off -> "+inhalt;
	} 
	
// Trigger_cmd1
 	if (befehl == "MSwitch_cmd1"){
	inhalt= 	changevar(inhalt)
	configuration[8] = "#S .Trigger_cmd_on -> "+inhalt;
	} 
	
// Trigger_cmd2
 	if (befehl == "MSwitch_cmd2"){
	inhalt= 	changevar(inhalt)
	configuration[4] = "#S .Trigger_cmd_off -> "+inhalt;
	} 
	
	
// comand_priority
	if (befehl == "PRIORITY" ){
	var device =  document.getElementById('bank6').value.split("\n");
	device[13]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	} 
	
	if (befehl == "HIDEDISPLAY" ){
	var device =  document.getElementById('bank6').value.split("\n");
	device[19]="#[NF]0";
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	// comand_HIDE
	if (befehl == "HIDE" ){
	var device =  document.getElementById('bank6').value.split("\n");
	device[19]="#[NF]0";
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	
// comand_ID
	if (befehl == "ID" ){
	var device =  document.getElementById('bank6').value.split("\n");
	device[14]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	

// comand_cmd1 und 2
	if (befehl == "comand_cmd1" || befehl == "comand_cmd2"){
		if (befehl == "comand_cmd1"){
			var field1 =1;
			var field2 =3;
		}
		if (befehl == "comand_cmd2"){
			var field1 =2;
			var field2 =4;
		}
		
	inhalt = inhalt.split(" ");
	var first =  inhalt.shift();
	var second = inhalt.join(" ");
	
	first = changevar(first);
	second = changevar(second);

	var device =  document.getElementById('bank6').value.split("\n");	
	if (document.getElementById('bank1').value == "FreeCmd")
	{	
	first = first.replace(/\n/g,';;');	
	second = second.replace(/\n/g,';;');
	
	first = first.replace(/\n/g,'#[nl]');
	first = first.replace(/:/g,'#[dp]');
	first = first.replace(/;/g,'#[se]');
	first = first.replace(/ /g,'#[sp]');
	first = first.replace(/\t/g,'#[tab]');
	first = first.replace(/\\/g,'#[bs]');
	first = first.replace(/,/g,'#[ko]');
	first = first.replace(/\|/g,'#[wa]');
	first = first.replace(/\|/g,'#[wa]');

	second = second.replace(/\n/g,'#[nl]');
	second = second.replace(/:/g,'#[dp]');
	second = second.replace(/;/g,'#[se]');
	second = second.replace(/ /g,'#[sp]');
	second = second.replace(/\t/g,'#[tab]');
	second = second.replace(/\\/g,'#[bs]');
	second = second.replace(/,/g,'#[ko]');
	second = second.replace(/\|/g,'#[wa]');
	second = second.replace(/\|/g,'#[wa]');

	device[field1]= "#[NF]cmd"
	device[field2]="#[NF]"+first+" "+second;
	}
	else
	{
	device[field1]= "#[NF]"+first;
	device[field2]="#[NF]"+second;
	}
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
// cmd_repeat
	if (befehl == "cmd_repeat"){
	var device =  document.getElementById('bank6').value.split("\n");
	device[11]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	// cmd_repeat_time
	if (befehl == "cmd_repeat_time"){
	var device =  document.getElementById('bank6').value.split("\n");
	device[12]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	// delay_cmd1
	if (befehl == "delay_cmd1"){
		inhalt = changevar(inhalt);
	var device =  document.getElementById('bank6').value.split("\n");
	device[7]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	// delay_cmd2
	if (befehl == "delay_cmd2"){
		
		inhalt = changevar(inhalt);
	var device =  document.getElementById('bank6').value.split("\n");
	device[8]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	// condition_cmd1
	if (befehl == "condition_cmd1"){
		 
	inhalt = changevar(inhalt);	
		
	var device =  document.getElementById('bank6').value.split("\n");
	device[9]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	// condition_cmd2
	if (befehl == "condition_cmd2"){
		
		inhalt = changevar(inhalt);
		
	var device =  document.getElementById('bank6').value.split("\n");
	device[10]="#[NF]"+inhalt;
	document.getElementById('bank6').value=device.join("\n");
	configuration =  makedevice(configuration);
	}
	
	// Device_to_switch
	if (befehl == "Device_to_switch"){
		inhalt = changevar(inhalt);
	if (inhalt == "free"){ inhalt = "FreeCmd";}
	
	defineddevices.push(inhalt);

	var inhalt1 = configuration[12].split("-> ");	
	var inhalt2 = inhalt1[1].split("#\[ND\]");
	var anzdevices=inhalt2.lenght;
	if (anzdevices === undefined){anzdevices=0;}
	var satz = inhalt1[1].split(",");
	if (satz[0] == "no_device"){
		satz.shift(); 
	}
	

	//conflines =  configstart.length
	document.getElementById('bank1').value = inhalt;
	
	var anzahl =0;
	for (i = 0; i < defineddevices.length; i++) 
		{
			if (document.getElementById('bank1').value ==defineddevices[i])
			{
				anzahl++;
			}
		}

	satz.push(inhalt+"-AbsCmd"+anzahl); 
	var newsatz = satz.join(",");
	configuration[12] = "#S .Device_Affected -> "+newsatz;
	emptydevice[0]=inhalt+"-AbsCmd"+anzahl;
	document.getElementById('bank6').value = emptydevice.join("\n");
	configuration =  makedevice(configuration);
	} 
var newconfig =configuration.join("\n");
document.getElementById('rawconfig10').value = newconfig;
return;
}

// #################

function makedevice(configuration){
	
	var device=document.getElementById('bank6').value;
	device = device.replace(/#\[NF\]/g,'');
	device =device.split("\n");
    if(device.length!==23) throw new Error("V6.3: Ein Befehlszweig muss 23 Felder enthalten.");

	var anzahl =0;
	for (i = 0; i < defineddevices.length; i++) 
		{
			if (document.getElementById('bank1').value ==defineddevices[i])
			{
				
				anzahl++;
			}
		}
	
	document.getElementById('bank7').value=device.join("#[NF]");
	var key  = document.getElementById('bank1').value+"-AbsCmd"+anzahl;

	Devices[key] = document.getElementById('bank7').value;
	var newmasterline ="";
	var affected= configuration[12].split("-> ");
	var affecteddevices = affected[1].split(",");

	for (var i = 0; i < affecteddevices.length; i++) {
		var name = affecteddevices[i];
		newmasterline += Devices[name]+"#[ND]";
    }
	
	newmasterline=newmasterline.substr(0,newmasterline.length - 5);
	configuration[18] = "#S .Device_Affected_Details_new -> "+newmasterline;
	return configuration;
}

// #################

function makecmdhashtemp(line){
	if (line === undefined){
		return;
	}
	
	
	var retoption = '<select id =\"comand\" name=\"\" onchange=\"javascript: selectcmdoptionstemp(this.value)\">';
	retoption +='<option selected value=\"0\">Befehl wählen</option>';
	
	sets = new Object();
	var cmdset = new Array;
	cmdset = line.split(" ");
	var anzahl = cmdset.length;
	
	for (i=0; i<anzahl; i++)
		{
		aktset = cmdset[i].split(":");	
		sets[aktset[0]]=aktset[1];
		if (aktset[0] != ""){
		retoption +='<option value='+aktset[0]+'>'+aktset[0]+'</option>';
			}
		}
	retoption +='</select>';
	
	return retoption;
}

// #################

function selectcmdoptionstemp(inhalt){
 // t("erstelle  params ");
	
	document.getElementById('setcmd1temp').innerHTML ='';
	// wenn undefined textfeld erzeugen
	
	if (sets[inhalt] == 'noArg'){ return;}
	// wenn noarg befehl übernehmen
	if (sets[inhalt] === undefined){ 
	retoption1 = '<input name=\"\" id=\"comand1\" type=\"text\" value=\"'+PREASSIGMENT+'\">&nbsp;';
	document.getElementById('setcmd1temp').innerHTML = retoption1;
	return;
	}
	
	
	// wenn liste subcmd erzeugen
	var retoption1;


	var cmdset1= new Array;
	cmdset1= sets[inhalt].split(",");
	console.log(cmdset1);
	var anzahl = cmdset1.length;
	
		retoption1 = '<input style=\'background-color : #d1d1d1\' readonly name=\"\" id=\"comand1\" type=\"text\" value=\"'+PREASSIGMENT+'\"><br>&nbsp;<br>';
		
		retoption1 +="<div class='fhemWidget' cmd='wizardcont' reading='container' dev='"+devicename+"' arg='"+cmdset1+"' current='10'></div>";
		
		document.getElementById('setcmd1temp').innerHTML = retoption1;
		
		var r = $("head").attr("root");
		if(r)
		FW_root = r;
		FW_replaceWidgets($("html"));
		return;
//	}
	
	// nicht genutzt
	retoption1 = '<select id =\"comand1\" name=\"\">';
	retoption1 +='<option selected value=\"0\">Option wählen</option>';
	
	for (i=0; i<anzahl; i++)
		{
		retoption1 +='<option value='+cmdset1[i]+'>'+cmdset1[i]+'</option>';
		}
	retoption1 +='</select>';
	document.getElementById('setcmd1temp').innerHTML = retoption1;
	return;
}


// ######################
function changevar(text){
	if ( text === undefined || text == "undefined"){ 
	return text;
	}
	
 	for (var key in WIZARDVARS) {
		//alert (key);
		var replace = "\\"+key+"\\b";
        var re = new RegExp(replace,"g");
        newtest=text.replace(re, WIZARDVARS[key]);
		text= newtest;
		}
return text;
}
 
// ##################################



// ##################################
function renewdevices(data,newtemplate,newcmd)
{
	parts = data.split("\[TRENNER\]");
	newdevices = parts[0].split("\[|\]");
	newcmds = parts[1].split("\[|\]");

	for (i = 0; i < newdevices.length; i++) 
	{
		
	GROUPS.push(newdevices[i]); 
	GROUPSCMD.push(newcmds[i]); 
		
	}
	newtemplate=newcmd+"\n"+newtemplate;
	starttemplate(newtemplate);
	return;
}

// ##################################
// erhält deten von fhem.pl über gesetzte widgets
function setargument(argument){
document.getElementById('comand1').value=argument;
return;
}


function setargument(argument){
	var help = "";
}


// Template handbook and presentation layer (does not change interpreter or import).
function MSwitch_templateHelpInit(){
    if(typeof document.createElement!=='function')return;
    const mode=document.getElementById('mode'), editor=document.getElementById('empty');
    const picker=document.getElementById('templatefile'), openTemplate=document.getElementById('importTEMPLATE');
    const page=document.getElementById('msw-import-frame-card')||document.getElementById('msw-import-card');
    if(!mode||!editor||!picker||!openTemplate||document.getElementById('msw-template-help')||(page&&page.dataset.selection!=='wizard'))return;
    const make=(tag,cls,label)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(label!==undefined)e.textContent=label;return e;};
    const button=(label,cls)=>{const b=make('button',cls,label);b.type='button';return b;};
    const source=make('style');
    source.textContent=".msw-template-menu,.msw-template-editor,.msw-template-help-host{--th-paper:var(--msw-import-card-bg,Canvas);--th-soft:var(--msw-import-soft,Canvas);--th-ink:var(--msw-import-ink,CanvasText);--th-line:var(--msw-import-border,#b8bdb0);--th-accent:var(--msw-import-accent,#267039)}\n#mode.msw-template-menu,#empty.msw-template-editor,.msw-template-help-host{box-sizing:border-box;border:1px solid var(--th-line);border-radius:11px;padding:13px;background:var(--th-soft);color:var(--th-ink);margin:7px 0 12px;max-width:100%}\n.msw-template-help-host[hidden]{display:none!important}\n.msw-template-toolbar,.msw-template-editor-header{display:flex;flex-wrap:wrap;gap:12px;align-items:flex-end;justify-content:space-between}\n.msw-template-selectgroup,.msw-template-name{flex:1;min-width:0;max-width:100%}\n.msw-template-label{display:block;font-size:12px;font-weight:650;margin:0 0 5px;color:var(--th-ink)}\n.msw-template-selectrow,.msw-template-editor-actions,.msw-template-other{display:flex;flex-wrap:wrap;align-items:center;gap:7px}\n#mode.msw-template-menu :is(input,select,button),#empty.msw-template-editor :is(input,button){margin:0!important;border-radius:7px;min-height:36px;font:inherit;max-width:100%;box-sizing:border-box}\n#mode.msw-template-menu #templatefile{flex:1;min-width:130px;max-width:100%;width:auto!important}\n#mode.msw-template-menu #importTEMPLATE{background:var(--th-accent)!important;color:white!important;border-color:var(--th-accent)!important;font-weight:600;cursor:pointer}\n#mode.msw-template-menu .msw-template-helpbutton{color:var(--th-accent);background:var(--th-paper);border:1px solid var(--th-line);padding:7px 12px;font-weight:600;cursor:pointer;white-space:nowrap}\n#mode.msw-template-menu .msw-template-helpbutton[aria-expanded=true]{background:var(--th-accent);color:#fff;border-color:var(--th-accent)}\n.msw-template-meta{margin-top:11px;padding-top:8px;border-top:1px solid var(--th-line);font-size:11px;opacity:.8;display:flex;flex-wrap:wrap;justify-content:space-between;gap:6px;overflow-wrap:anywhere}\n.msw-template-tech summary{cursor:pointer}.msw-template-tech div{max-width:100%;overflow-wrap:anywhere}\n.msw-template-other{margin-top:10px}\n#empty.msw-template-editor #templatename{width:100%;max-width:100%;min-width:0;background:var(--th-paper)!important}\n#empty.msw-template-editor #emptyarea{display:block;width:100%!important;min-height:250px;height:340px;max-width:100%;resize:vertical;box-sizing:border-box;font:13px/1.55 ui-monospace,Consolas,monospace!important;background:var(--th-paper)!important;color:var(--th-ink)!important;padding:13px!important;border:1px solid var(--th-line);border-radius:8px;white-space:pre;overflow:auto}\n.msw-template-editor-header{margin-bottom:13px}.msw-template-name{min-width:min(160px,100%)}.msw-template-editor-footer{display:flex;justify-content:flex-end;margin-top:12px}\n#empty.msw-template-editor #execbutton{background:var(--th-accent)!important;color:white!important;border-color:var(--th-accent)!important;font-weight:600;padding:8px 14px;cursor:pointer}\n#empty.msw-template-editor #decode{padding:10px;margin-bottom:12px;border:1px solid var(--th-line);border-radius:8px;background:var(--th-paper)}\n#msw-import-frame-card.msw-import-wizard-modern #importTemplate1{border-radius:9px;overflow-wrap:anywhere}\n#msw-import-frame-card.msw-import-wizard-modern #importTemplate1 :is(select:not([multiple]),input[type=text]){min-height:36px}\n@media(max-width:500px){.msw-template-toolbar,.msw-template-editor-header{display:block}.msw-template-toolbar .msw-template-helpbutton{margin-top:9px!important}.msw-template-editor-actions{margin-top:9px}.msw-template-meta{display:block}.msw-template-selectrow{align-items:stretch}.msw-template-selectrow #importTEMPLATE{flex:1}.msw-template-editor-footer #execbutton{width:100%}}\n";
    document.head.appendChild(source);
    mode.classList.add('msw-template-menu');
    const toolbar=make('div','msw-template-toolbar'), selectGroup=make('div','msw-template-selectgroup');
    const label=make('label','msw-template-label','Vorlage auswählen');label.htmlFor=picker.id;
    const selectRow=make('div','msw-template-selectrow');
    picker.options[0].textContent='Neue eigene Vorlage';
    openTemplate.value='Vorlage öffnen';
    // Retain original nodes, IDs and onclick handlers. Other import types remain available.
    const extra=['config','importat','importnotify'].map(id=>document.getElementById(id)).filter(e=>e&&e.tagName==='INPUT');
    const other=make('div','msw-template-other');
    extra.forEach(e=>other.appendChild(e));
    selectRow.append(picker,openTemplate);
    selectGroup.append(label,selectRow);
    const helpButton=button('ⓘ  Template-Hilfe','msw-template-helpbutton');
    helpButton.setAttribute('aria-expanded','false');helpButton.setAttribute('aria-controls','msw-template-help');
    toolbar.append(selectGroup,helpButton);
    // Keep the version text for the embedded wizard's startup detection.
    const meta=make('div','msw-template-meta','Wizard Version: '+version+' · Datenstruktur '+(typeof MSDATAVERSION!=='undefined'?MSDATAVERSION:''));
    const technical=make('details','msw-template-tech');
    technical.append(make('summary','','Vorlagenquelle'),make('div','',String(templatefile)));
    meta.appendChild(technical);
    const keep=['config','importat','importnotify'].map(id=>document.getElementById(id)).filter(e=>e&&e.tagName!=='INPUT');
    mode.replaceChildren(...keep,toolbar);
    if(extra.length)mode.appendChild(other);
    mode.appendChild(meta);

    const host=make('div','msw-template-help-host');
    host.id='msw-template-help';host.hidden=true;mode.after(host);
    let openHelp;
    const setOpen=(open,trigger)=>{
        if(!openHelp)openHelp=createHelp();
        openHelp(open,trigger);
    };
    helpButton.addEventListener('click',()=>setOpen(host.hidden,helpButton));
    function createHelp(){
    const shadow=host.attachShadow({mode:'open'});
    shadow.innerHTML="<style>select,select option,select optgroup{font-family:system-ui,sans-serif!important;font-size:16px!important;font-weight:400!important;font-style:normal!important;text-size-adjust:100%;-webkit-text-size-adjust:100%}:host{display:block;font:inherit;color:var(--th-ink);--paper:var(--th-paper,Canvas);--soft:var(--th-soft,Canvas);--ink:var(--th-ink,CanvasText);--line:var(--th-line,#b8bdb0);--accent:var(--th-accent,#267039)}\n*,*::before,*::after{box-sizing:border-box}\n[hidden]{display:none!important}\n.th-head{display:flex;justify-content:space-between;align-items:flex-start;gap:12px;padding:2px 0 12px;border-bottom:1px solid var(--line);margin-bottom:12px}\n.th-head h2{color:var(--accent);font-size:20px;line-height:1.2;margin:0 0 4px;font-weight:750}.th-head p{font-size:12px;opacity:.75;margin:0;line-height:1.4}\nbutton{color:var(--ink);font:inherit;background:var(--paper);border:1px solid var(--line);border-radius:6px;padding:7px 10px;cursor:pointer}button:focus-visible,input:focus-visible{outline:2px solid var(--accent);outline-offset:2px}\n#th-close{white-space:nowrap;color:var(--accent);font-size:12px}\n.th-grid{display:grid;grid-template-columns:minmax(150px,210px) minmax(0,1fr);gap:12px;align-items:start}\n.th-nav{min-width:0;background:var(--paper);border:1px solid var(--line);border-radius:8px;padding:9px}\n.th-nav label{font-size:12px;font-weight:650;display:block;margin-bottom:5px}\n#th-search{width:100%;min-width:0;border:1px solid var(--line);border-radius:6px;background:var(--paper);color:var(--ink);padding:9px;font:inherit;font-size:13px}\n#th-status{font-size:11px;min-height:13px;opacity:.7;padding:3px 0}\n.th-navlist{display:grid;gap:3px;max-height:440px;overflow:auto}\n.th-navlist button{text-align:left;font-size:12px;line-height:1.35;border:1px solid transparent;background:transparent;padding:7px 8px;overflow-wrap:anywhere}\n.th-navlist button:hover,.th-navlist button.active{background:var(--soft);border-color:var(--line);color:var(--accent);font-weight:600}\n.th-scroll{max-height:min(540px,65vh);overflow:auto;overscroll-behavior:contain;border:1px solid var(--line);padding:17px;border-radius:8px;background:var(--paper);min-width:0;scrollbar-color:var(--line) var(--paper)}\n.chapter{font-size:13px;line-height:1.65;overflow-wrap:anywhere}\n.chapter h2{font-size:19px;color:var(--accent);line-height:1.25;margin:0 0 13px}.chapter h3{font-size:15px;line-height:1.3;margin:21px 0 8px}\n.chapter p{margin:0 0 10px}.chapter ol{padding-left:22px;margin:9px 0 14px}.chapter li{margin:4px 0}\n.notice{display:block;border:1px solid var(--line);border-left:3px solid #bd9637;border-radius:6px;padding:12px;margin:12px 0;background:var(--soft)}\n.table-wrap{overflow:auto;margin:12px 0 15px;border:1px solid var(--line);border-radius:7px}\ntable{width:100%;border-collapse:collapse;font-size:12px;line-height:1.5}th,td{text-align:left;vertical-align:top;padding:8px 9px}th{background:var(--soft);font-weight:700;color:var(--accent)}td{border-top:1px solid var(--line)}td:first-child{min-width:96px}code{font:12px/1.5 ui-monospace,Consolas,monospace;background:var(--soft);border-radius:3px;padding:2px 4px}\n.snippet{margin:13px 0 16px;border:1px solid var(--line);border-radius:7px;overflow:hidden}.snippet-head{display:flex;align-items:center;justify-content:space-between;background:var(--soft);padding:6px 9px;font-size:11px;color:var(--accent);font-weight:600;border-bottom:1px solid var(--line)}\n.copy{font-size:11px;padding:4px 8px;color:var(--accent)}pre{margin:0;padding:13px;overflow:auto;line-height:1.55;background:var(--paper);color:var(--ink)}pre code{font-size:12px;white-space:pre;background:none;padding:0;overflow-wrap:normal}\n.th-empty{font-size:13px;padding:12px}.th-footer{font-size:11px;opacity:.75;margin:9px 0 0;line-height:1.4}\n@media(max-width:640px){.th-grid{grid-template-columns:1fr}.th-navlist{grid-template-columns:repeat(2,minmax(0,1fr));max-height:145px}.th-scroll{max-height:56vh;padding:12px}.th-head h2{font-size:17px}.chapter h2{font-size:17px}}\n</style><header class=\"th-head\"><div><h2>MSwitch Template-Handbuch</h2><p>Sprache, Funktionen und Beispiele · Deutsch · Version 8.0.13</p></div><button type=\"button\" id=\"th-close\">Schließen ×</button></header><div class=\"th-grid\"><nav class=\"th-nav\" aria-label=\"Kapitel\"><label for=\"th-search\">Handbuch durchsuchen</label><input id=\"th-search\" type=\"search\" placeholder=\"z. B. VARASK, Timer\"><div id=\"th-status\" aria-live=\"polite\"></div><div class=\"th-navlist\"><button type=\"button\" data-chapter=\"0\">Was ist ein MSwitch-Template?</button><button type=\"button\" data-chapter=\"1\">Dein erstes Template</button><button type=\"button\" data-chapter=\"2\">Regeln der Sprache</button><button type=\"button\" data-chapter=\"3\">Abfragen und Variablen</button><button type=\"button\" data-chapter=\"4\">Direkte Konfiguration und Eingabedialoge</button><button type=\"button\" data-chapter=\"5\">Alle Konfigurationsziele (SET)</button><button type=\"button\" data-chapter=\"6\">Attribute und Readings</button><button type=\"button\" data-chapter=\"7\">Verzweigungen, Wiederholungen und Dialoge</button><button type=\"button\" data-chapter=\"8\">Sonderzeichen und Kodierung</button><button type=\"button\" data-chapter=\"9\">Drei vollständige Praxisbeispiele</button><button type=\"button\" data-chapter=\"10\">Fehler suchen und sicher testen</button><button type=\"button\" data-chapter=\"11\">Sonderfälle der Version 8.0.13</button></div></nav><div class=\"th-scroll\" tabindex=\"0\" role=\"region\" aria-label=\"Handbuchinhalt\"><section class=\"chapter\" id=\"kapitel-1\"><h2>Was ist ein MSwitch-Template?</h2><p>Ein Template ist eine Textdatei, die beschreibt, wie der MSwitch-Wizard eine Gerätekonfiguration aufbauen soll. Die MSwitch-Template-Sprache verbindet feste Konfigurationsvorgaben mit interaktiven Fragen. Dadurch kann dieselbe Vorlage auf unterschiedlichen FHEM-Installationen verwendet werden: Der Anwender wählt seine Geräte und beantwortet die Fragen, der Wizard baut daraus die passende MSwitch-Konfiguration.</p><p>Ein Template ist kein FHEM-Gerät, kein Perl-Programm und keine Liste unmittelbar auszuführender FHEM-Befehle. Es wird in der Oberfläche zeilenweise durch den Wizard interpretiert. Das Ergebnis enthält Readings, Attribute, Auslöser, Zeitsteuerungen und Aktionszweige. Erst durch Übernahme dieser Konfiguration erhält das MSwitch seine spätere Aufgabe.</p><div class=\"table-wrap\"><table><thead><tr><th>Ebene</th><th>Aufgabe</th><th>Beispiel</th></tr></thead><tbody></tbody></table></div><p>|---|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>Template-Sprache</th><th>Erstellt die Konfiguration beim Einrichten</th><th><code>VARASK&gt;&gt;$ZIEL&gt;&gt;Welches Gerät?</code></th></tr></thead><tbody><tr><td>MSwitch-Bedingung</td><td>Wird bei der späteren Ausführung geprüft</td><td><code>[Sensor:temperature] &lt; 20</code></td></tr><tr><td>Wizard-Bedingung</td><td>Verzweigt bereits beim Erstellen</td><td><code>IF&gt;&gt;$ANZAHL &lt; 3&gt;&gt;VARINC&gt;&gt;$ANZAHL</code></td></tr></tbody></table></div><p>Die Namen in den Beispielen sind Platzhalter für Geräte deiner Installation. Du musst nicht programmieren können, solltest aber die grundlegenden Funktionen eines MSwitch kennen.</p><aside class=\"notice\"><strong>Wichtig:</strong> Verwende zum Experimentieren ein neues, entbehrliches MSwitch. Eine übernommene Vorlage ersetzt die bestehende MSwitch-Konfiguration und ist kein Zusammenführen mit den bisherigen Einstellungen. Sichere vorhandene Geräte vorher. Manche Wizard-Funktionen (Whitelist, Eventmonitor, Gerätegruppen) senden bereits während der Einrichtung Befehle an FHEM. Lade nur vertrauenswürdige Templates, da Bedingungen des Wizards JavaScript auswerten können und die erstellten Aktionen später auch Perl-Code ausführen können.</aside></section><section class=\"chapter\" id=\"kapitel-2\"><h2>Dein erstes Template</h2><p>Öffne in der MSwitch-Einrichtung den Bereich für vorhandene Konfigurationen bzw. Vorlagen. Wähle im Vorlagen-Wizard den Template-Import und in der Vorlagenauswahl <code>empty_template</code> (leere Vorlage). Die Bezeichnungen können je nach Oberflächenstand abweichen. Im Textfeld kannst du eigenen Template-Code eingeben.</p><p>Kopiere zunächst dieses kleine, bewusst harmlose Beispiel:</p><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code># Mein erstes Template – ein Testgeraet ohne Aktionen\nMINIMAL&gt;&gt;6.3\nSET&gt;&gt;INFO&gt;&gt;Mein erstes MSwitch\nATTR&gt;&gt;SET&gt;&gt;MSwitch_Mode&gt;&gt;Dummy\nATTR&gt;&gt;SET&gt;&gt;room&gt;&gt;MSwitch_Test\nSET&gt;&gt;READING&gt;&gt;beschreibung&gt;&gt;Mein erstes Template\nSET&gt;&gt;READING&gt;&gt;testwert&gt;&gt;42</code></pre></div><p>Was geschieht?</p><ol><li>Die erste Zeile ist ein Kommentar.</li><li><code>MINIMAL</code> prüft die benötigte Datenstruktur.</li><li><code>SET&gt;&gt;INFO</code> zeigt einen Hinweis im Wizard an.</li><li>Das Attribut MSwitch_Mode konfiguriert den Dummy-Modus. Es gibt keine automatische Schaltaktion.</li><li>Das Gerät wird dem Raum MSwitch_Test zugeordnet.</li><li>Zwei Readings werden mit festen Werten angelegt.</li></ol><p>Klicke auf „Template ausführen“. Bei der leeren Vorlage entsteht zunächst eine Konfiguration. Mit „MSwitch erstellen“ kannst du diese übernehmen. Der moderne eingebettete Assistent verwendet seinen eigenen Importdialog. Kontrolliere anschließend Raum, Betriebsart und Readings. Ein aus der Liste geladenes Template kann nach dem letzten Schritt direkt die Übernahme anstoßen. Teste daher lieber zuerst im leeren Editor.</p><h3>Vorlagen speichern und erneut nutzen</h3><p>„Template speichern“ speichert den <strong>Quelltext</strong> unter dem angegebenen Vorlagennamen, nicht die bereits ausgefüllte MSwitch-Konfiguration. Verwende einfache Namen wie <code>Meine_Lampensteuerung</code>, ohne Dateiendung. Lokale Vorlagen liegen unter <code>FHEM/MSwitch/&lt;Name&gt;.txt</code> und erscheinen als lokale Einträge in der Auswahl. Der Wizard ruft diese über das Modul ab. Die letzte im leeren Editor ausgeführte Vorlage kann zusätzlich für etwa zwölf Stunden im Browser-Cookie erhalten bleiben. Das ist kein dauerhaftes Backup.</p><p>Eine normale Textdatei mit der Endung .txt genügt. Empfohlen sind Unix-Zeilenumbrüche (LF) und einfache, möglichst ASCII-basierte technische Bezeichner. Du musst die Datei weder als Hexcode noch als FHEM-Export formatieren.</p></section><section class=\"chapter\" id=\"kapitel-3\"><h2>Regeln der Sprache</h2><h3>Aufbau einer Zeile</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SET&gt;&gt;Trigger_device&gt;&gt;Fensterkontakt\nATTR&gt;&gt;SET&gt;&gt;MSwitch_Mode&gt;&gt;Notify\nVARASK&gt;&gt;$ZIEL&gt;&gt;Wie heisst das Zielgeraet?\n# Ein Kommentar beginnt in Spalte eins</code></pre></div><p>Die Zeichenfolge <code>&gt;&gt;</code> trennt die Bestandteile. Pro Zeile genau eine Anweisung. Groß- und Kleinschreibung sind wichtig: <code>comand_cmd1</code> ist absichtlich mit einem m geschrieben, <code>PREASSIGMENT</code> ebenfalls genau so übernehmen. Keine Leerzeichen vor den Schlüsselwörtern oder um die Trenner hinzufügen. Leere Zeilen und mit # beginnende Zeilen dienen der Übersicht. Inline-Kommentare sind nicht vorgesehen. Der Trenner darf nicht als normaler Bestandteil eines Wertes auftreten; es gibt dafür keinen allgemeinen Escape-Mechanismus.</p><p>Die Syntaxmuster dieser Anleitung verwenden spitze Klammern als Platzhalter. Diese Klammern werden beim Schreiben des Templates <strong>nicht</strong> übernommen. Echte MSwitch-Ausdrücke wie <code>[Sensor:temperature]</code> behältst du hingegen einschließlich ihrer Klammern.</p><h3>Grundkonfiguration und Reihenfolge</h3><p>Der Wizard beginnt mit einem weitgehend leeren Konfigurationsgerüst ohne Trigger oder Aktionen. Setze den Betriebsmodus und die gewünschten Attribute ausdrücklich. Lege Trigger und dazugehörige Events vor den Aktionsgeräten fest. Der Wizard benutzt intern dasselbe Feld für das zuletzt gewählte Trigger- oder Aktionsgerät. Deshalb kann eine Event-Abfrage nach der Wahl eines Aktionsgeräts den falschen Bezug haben.</p><p>Jede Anweisung <code>SET&gt;&gt;Device_to_switch</code> erzeugt einen neuen Aktionszweig. Die folgenden Befehls-, Verzögerungs-, Bedingungs- und ID-Einstellungen beziehen sich auf genau diesen Zweig. Beim erneuten Anlegen desselben Geräts wird automatisch eine weitere interne AbsCmd-Nummer vergeben.</p></section><section class=\"chapter\" id=\"kapitel-4\"><h2>Abfragen und Variablen</h2><p>Wizard-Variablen sind Platzhalter, die während der Einrichtung mit Werten gefüllt und an vielen Stellen im Template ersetzt werden. Verwende eindeutige Namen beginnend mit $, am besten aus Buchstaben, Ziffern und Unterstrichen. <code>$TPL_ZIEL</code> ist beispielsweise ein guter Name. Groß-/Kleinschreibung bleibt relevant. Bereits vorhandene Werte werden bei der Zuweisung und abschließend im Konfigurationstext durch einfache Textersetzung eingesetzt. Nicht alle Anweisungen lösen Variablen zum selben Zeitpunkt auf.</p><div class=\"table-wrap\"><table><thead><tr><th>Anweisung</th><th>Bedeutung</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th><code>VARSET&gt;&gt;$NAME&gt;&gt;Wert</code></th><th>Fester Wert oder bereits aufgelöster Variableninhalt</th></tr></thead><tbody><tr><td><code>VARDEVICES&gt;&gt;$NAME&gt;&gt;Frage</code></td><td>Auswahl eines oder mehrerer Geräte; Ergebnis kommasepariert</td></tr><tr><td><code>VARREADING&gt;&gt;$NAME&gt;&gt;Gerät&gt;&gt;Frage</code></td><td>Reading eines vorhandenen Geräts auswählen</td></tr><tr><td><code>VAREVENT&gt;&gt;$NAME&gt;&gt;Frage</code></td><td>Event über den Eventmonitor erfassen</td></tr><tr><td><code>VARINC&gt;&gt;$NAME</code></td><td>Numerisch um eins erhöhen</td></tr><tr><td><code>VARDEC&gt;&gt;$NAME</code></td><td>Numerisch um eins verringern</td></tr><tr><td><code>PREASSIGMENT&gt;&gt;Wert</code></td><td>Vorgabewert für folgende passende Eingabefelder</td></tr><tr><td><code>PREASSIGMENT&gt;&gt;</code></td><td>Vorgabewert wieder löschen</td></tr></tbody></table></div><h3>Werte abfragen und wiederverwenden</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>VARSET&gt;&gt;$TPL_RAUM&gt;&gt;MSwitch_Test\nPREASSIGMENT&gt;&gt;25\nVARASK&gt;&gt;$TPL_GRENZE&gt;&gt;Welcher Grenzwert soll gelten?\nPREASSIGMENT&gt;&gt;\nATTR&gt;&gt;SET&gt;&gt;room&gt;&gt;$TPL_RAUM\nSET&gt;&gt;READING&gt;&gt;grenzwert&gt;&gt;$TPL_GRENZE</code></pre></div><p>Der Raum ist fest vorgegeben. Der Benutzer sieht als Vorschlag 25 und kann ihn ändern. Sein Wert wird im Reading grenzwert gespeichert. Der Vorgabewert bleibt sonst auch in nachfolgenden Eingabefeldern aktiv; lösche ihn nach Gebrauch. Nicht jedes Widget unterstützt diesen Vorgabewert, beispielsweise hat die Optionsauswahl keine solche Vorauswahl und das FreeCmd-Textfeld kann leer beginnen.</p><h3>Geräte und Readings auswählen</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>VARDEVICES&gt;&gt;$TPL_SENSOR&gt;&gt;Bitte genau ein Sensorgeraet waehlen.\nVARREADING&gt;&gt;$TPL_READING&gt;&gt;$TPL_SENSOR&gt;&gt;Welches Reading?\nSET&gt;&gt;READING&gt;&gt;sensor&gt;&gt;$TPL_SENSOR\nSET&gt;&gt;READING&gt;&gt;messwertname&gt;&gt;$TPL_READING</code></pre></div><p>Die Geräteauswahl schreibt die ausgewählten Namen in ein Eingabefeld. Mehrere Geräte werden durch Kommas verbunden; für VARREADING und einzelne Aktionsgeräte muss genau <strong>ein</strong> gültiger Name vorliegen. VARREADING fragt die Readingliste des Geräts in FHEM ab und speichert dessen Namen, nicht den aktuellen Messwert. In 8.0.13 entfernt die JavaScript-Routine das letzte Zeichen der gelieferten Liste. Falls das letzte Reading dadurch verkürzt angezeigt wird, verwende stattdessen VARASK und lass den exakten Readingnamen eingeben. Kontrolliere die Auswahl.</p><h3>Events erfassen</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SELECT&gt;&gt;Trigger_device&gt;&gt;Welches Geraet soll ausloesen?\nVAREVENT&gt;&gt;$TPL_EVENT&gt;&gt;Bitte das gewuenschte Event ausloesen und waehlen.\nSET&gt;&gt;MSwitch_cmd1&gt;&gt;$TPL_EVENT</code></pre></div><p>Der Eventmonitor beobachtet die Ereignisse des vorher gewählten Triggergeräts. Wähle beispielsweise das Event eines Fenstersensors. VAREVENT entfernt bei einem einzelnen Triggergerät das erste durch Doppelpunkt abgetrennte Feld (den Gerätenamen). Wenn du manuell einträgst, verwende daher beispielsweise <code>Fensterkontakt:state:open</code>, sodass in der Variablen <code>state:open</code> landet. Bei globalem Trigger bleibt der Gerätename enthalten. Prüfe bei Mehrfachauswahl und Events mit zusätzlichen Doppelpunkten das Ergebnis besonders sorgfältig; die Monitor-Aufbereitung zerlegt die Meldungen an Leerzeichen; die VAREVENT-Übernahme entfernt bei mehreren Ereignissen nur das erste Präfix.</p><p>Wenn eine feste Event-Syntax bereits bekannt ist, ist eine direkte ASK- oder SET-Anweisung häufig einfacher. Die spätere Eventverarbeitung folgt der normalen MSwitch-Syntax.</p><h3>Variablen sind keine FHEM-Readings</h3><p><code>VARSET</code> setzt einen Wizard-Platzhalter und kein Reading. Für ein Reading verwende <code>SET&gt;&gt;READING&gt;&gt;Name&gt;&gt;Wert</code>. Auch FHEM-Laufzeitvariablen wie $EVENT, $EVTPART3, $SELF, $ARG oder $name sind etwas anderes. Definiere im Wizard keine gleichnamigen Variablen, wenn diese Ausdrücke später im MSwitch ausgewertet werden sollen. Die Textersetzung erkennt Wortgrenzen, ist aber keine typisierte Variablensprache. Werte werden nicht automatisch gegen Anführungszeichen oder Sonderzeichen abgesichert. Ein Neustart des Templates setzt nicht sicher alle internen Variablen und Vorgaben zurück; beim Testen im Zweifel die Seite neu öffnen.</p></section><section class=\"chapter\" id=\"kapitel-5\"><h2>Direkte Konfiguration und Eingabedialoge</h2><p>Für viele Zielparameter gibt es vier Wege, einen Wert zu setzen. Die folgenden Beispiele beziehen sich auf den Raum bzw. das Triggergerät.</p><div class=\"table-wrap\"><table><thead><tr><th>Anweisung</th><th>Verwendung</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th><code>SET&gt;&gt;Ziel&gt;&gt;Wert</code></th><th>Wert ohne Benutzereingabe übernehmen</th></tr></thead><tbody><tr><td><code>OPT&gt;&gt;Ziel&gt;&gt;Werte&gt;&gt;Frage</code></td><td>Einen von mehreren festen Werten wählen</td></tr><tr><td><code>SELECT&gt;&gt;Ziel&gt;&gt;Frage</code></td><td>Passende dynamische Auswahl (Gerät, Gerätebefehl, Attributoption)</td></tr><tr><td><code>EVENT&gt;&gt;Ziel&gt;&gt;Frage</code></td><td>Event im Monitor auswählen und direkt dem Ziel zuweisen</td></tr></tbody></table></div><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SELECT&gt;&gt;Trigger_device&gt;&gt;Bitte das Triggergeraet waehlen.\nASK&gt;&gt;MSwitch_cmd1&gt;&gt;Welches Event soll CMD1 starten? Beispiel: state:on\nOPT&gt;&gt;MSwitch_cmd2&gt;&gt;state:off,no_trigger{Aus bei OFF,Kein CMD2-Trigger}&gt;&gt;Soll OFF ausloesen?</code></pre></div><p>Bei OPT stehen Werte kommasepariert hintereinander. Optional folgt unmittelbar eine Liste von Anzeigetexten in geschweiften Klammern. Beide Listen müssen gleich lang sein und dieselbe Reihenfolge haben. In diesem Beispiel sieht der Benutzer „Aus bei OFF“ und „Kein CMD2-Trigger“, gespeichert wird jedoch der jeweils zugeordnete technische Wert. Die Liste selbst ist keine Variablenabfrage und unterstützt keine zuverlässig maskierten Kommas.</p><p>SELECT zeigt bei Trigger_device eine Geräteauswahl und GLOBAL an. Bei Device_to_switch stehen Geräte und FreeCmd zur Wahl. Beim Ziel comand_cmd1 oder comand_cmd2 werden die vom aktuell gewählten Gerät angebotenen Set-Befehle samt passenden Parametern angezeigt; bei FreeCmd entsteht stattdessen ein freies Textfeld. Für andere Ziele ist SELECT keine beliebig intelligente Werteliste.</p><p>EVENT arbeitet mit demselben Monitor wie VAREVENT, setzt aber seinen Wert direkt in die Konfiguration. Anders als VAREVENT entfernt sein Callback nicht pauschal das erste Feld. Prüfe deshalb, welchen Ausdruck das Eingabefeld tatsächlich enthält, und passe ihn an den Triggerkontext an.</p></section><section class=\"chapter\" id=\"kapitel-6\"><h2>Alle Konfigurationsziele (SET)</h2><p>Die folgende Tabelle enthält die im Executor erkannten Ziele. Großschreibung, Unterstriche und die historische Schreibweise sind Teil der Sprache.</p><h3>Auslöser und Zeiten</h3><div class=\"table-wrap\"><table><thead><tr><th>Ziel</th><th>Funktion und Beispielwert</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>INFO</th><th>Dauerhafter Informationstext im Kopf des Wizards, z. B. Lampensteuerung</th></tr></thead><tbody><tr><td>Trigger_Whitelist</td><td>Erlaubte Triggergeräte/Devspec bei globalem Trigger, z. B. Sensor1,Sensor2</td></tr><tr><td>MSwitch_on</td><td>Event für MSwitch auf on und CMD1, z. B. state:on</td></tr><tr><td>MSwitch_off</td><td>Event für MSwitch auf off und CMD2, z. B. state:off</td></tr><tr><td>MSwitch_cmd1</td><td>Event für CMD1 ohne Umschaltung des eigenen Zustands</td></tr><tr><td>MSwitch_cmd2</td><td>Event für CMD2 ohne Umschaltung des eigenen Zustands</td></tr><tr><td>Trigger_condition</td><td>Übergeordnete MSwitch-Auslösebedingung, z. B. [Sensor:temperature] &lt; 20</td></tr><tr><td>Time_on</td><td>Zeitsteuerung für MSwitch on und CMD1</td></tr><tr><td>Time_off</td><td>Zeitsteuerung für MSwitch off und CMD2</td></tr><tr><td>Time_cmd1</td><td>Zeitsteuerung für CMD1</td></tr><tr><td>Time_cmd2</td><td>Zeitsteuerung für CMD2</td></tr><tr><td>READING</td><td>Name und Wert eines Readings; vier statt drei Felder</td></tr></tbody></table></div><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SET&gt;&gt;Trigger_device&gt;&gt;GLOBAL\nSET&gt;&gt;Trigger_Whitelist&gt;&gt;Fenster1,Fenster2\nSET&gt;&gt;MSwitch_cmd1&gt;&gt;Fenster1:state:open|Fenster2:state:open\nSET&gt;&gt;READING&gt;&gt;beschreibung&gt;&gt;Fensterueberwachung</code></pre></div><p>GLOBAL ist die Wizard-Schreibweise für all_events. Verwende bei globalem Trigger möglichst eine eng gefasste Whitelist. Im Gegensatz zu den meisten SET-Zielen sendet Trigger_Whitelist sofort einen FHEM-Befehl zur Aktualisierung der Benachrichtigungsliste. Ein globaler Eventausdruck muss den Gerätenamen berücksichtigen. no_trigger deaktiviert die jeweilige Eventzuordnung. Nutze das senkrechte Pipe-Zeichen | für die üblichen alternativen Events.</p><h3>Betriebsarten</h3><div class=\"table-wrap\"><table><thead><tr><th>MSwitch_Mode</th><th>Bedeutung</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>Full</th><th>Eigener on/off-Zustand und zwei Schaltkanäle</th></tr></thead><tbody><tr><td>Toggle</td><td>Wechselnder Schaltzustand bei den vorgesehenen Toggle-Auslösern; abhängig von normaler MSwitch-Logik</td></tr><tr><td>Dummy</td><td>Passive Nutzung als Gerät mit Readings/Set-Funktionen; keine regulären automatischen Aktionszweige</td></tr></tbody></table></div><p>Die Betriebsart wird mit <code>ATTR&gt;&gt;SET&gt;&gt;MSwitch_Mode&gt;&gt;Notify</code> gesetzt, nicht als SET-Ziel. Das Umstellen auf Dummy kann vorhandene Trigger- und Verzögerungsdaten entfernen. Wähle in Notify vorzugsweise MSwitch_cmd1/MSwitch_cmd2 und Time_cmd1/Time_cmd2. Für Full eignen sich insbesondere MSwitch_on/MSwitch_off und Time_on/Time_off.</p><h3>Zeitsteuerung im Detail</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SET&gt;&gt;Time_cmd1&gt;&gt;TIME=07:00|WDAY=1,2,3,4,5\nSET&gt;&gt;Time_cmd2&gt;&gt;TIME=22:00</code></pre></div><p>Zeitangaben werden später vom MSwitch-Timer ausgewertet, nicht vom Wizard selbst. Zeitformate:</p><div class=\"table-wrap\"><table><thead><tr><th>Ausdruck</th><th>Bedeutung</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>TIME=17:00</th><th>Fester Zeitpunkt</th></tr></thead><tbody><tr><td>RANDOM=20:00-21:00</td><td>Zufälliger Zeitpunkt im Fenster</td></tr><tr><td>WDAY=1,2,3,4,5</td><td>Wochentage, Montag = 1</td></tr><tr><td>WEEKEND=1</td><td>Wochenende/Feiertag gemäß FHEM, 0 bedeutet kein Wochenende</td></tr><tr><td>WEEK=10,11</td><td>Kalenderwochen; auch even/odd</td></tr><tr><td>CMONTH=1,2,12</td><td>Kalendermonate</td></tr><tr><td>CDAY=1,15,lastday</td><td>Kalendertag, letzter Tag; auch even/odd laut Modulcode</td></tr><tr><td>DATE=01.01.*</td><td>Datum, hier jährlich am 1. Januar</td></tr><tr><td>ID=2,3</td><td>Nur entsprechende Aktions-IDs</td></tr><tr><td>ARG=Text</td><td>Argument ist später als $ARG verfügbar</td></tr></tbody></table></div><p>Zusätze werden durch | verbunden, alle Filter müssen passen. Mehrere Zeitangaben für dasselbe Zielfeld verbindest du innerhalb einer Template-Zeile mit [NEXTTIMER], nicht durch mehrere SET-Anweisungen desselben Ziels, denn diese würden sich überschreiben.</p><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SET&gt;&gt;Time_cmd1&gt;&gt;TIME=07:00|WDAY=1,2,3,4,5[NEXTTIMER]TIME=09:00|WDAY=6,7</code></pre></div><p>Auch dynamische Zeiten aus Readings oder unterstützten Perl-Ausdrücken sind möglich, beispielsweise <code>TIME=[$SELF:weckzeit]</code>. Diese werden im Modul bei der Timerberechnung interpretiert. Das Modul wertet die Timerfilter bei der Planung aus, nicht als frei formulierte JavaScript-Bedingung. Je nach Änderungen müssen Timer neu berechnet werden. Prüfe anschließend die aktiven Timer in der MSwitch-Oberfläche.</p><h3>Aktionszweige</h3><p>Nach SET&gt;&gt;Device_to_switch beziehen sich alle nachfolgenden Ziele aus der folgenden Tabelle auf den aktuellen Zweig.</p><div class=\"table-wrap\"><table><thead><tr><th>Ziel</th><th>Wert / Funktion</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>Device_to_switch</th><th>Gerätename, FreeCmd (auch free) oder definierte Gerätegruppe; neuen Zweig anlegen</th></tr></thead><tbody><tr><td>comand_cmd2</td><td>Befehl für Kanal 2, z. B. off</td></tr><tr><td>delay_cmd1</td><td>Verzögerung Kanal 1, z. B. 00:00:05</td></tr><tr><td>delay_cmd2</td><td>Verzögerung Kanal 2</td></tr><tr><td>condition_cmd1</td><td>MSwitch-Bedingung für Kanal 1</td></tr><tr><td>condition_cmd2</td><td>MSwitch-Bedingung für Kanal 2</td></tr><tr><td>cmd_repeat</td><td>Anzahl der Befehlswiederholungen (Expertenfunktion)</td></tr><tr><td>cmd_repeat_time</td><td>Abstand der Befehlswiederholungen in Sekunden</td></tr><tr><td>PRIORITY</td><td>Ausführungspriorität, Standard 1</td></tr><tr><td>ID</td><td>Numerische Aktions-ID, Standard 0; zur gezielten Ausführung</td></tr><tr><td>HIDE</td><td>1 = Aktionszweig in der Oberfläche ausblenden, 0 = anzeigen</td></tr><tr><td>HIDEDISPLAY</td><td>Gleichbedeutend mit HIDE, identisches internes Feld</td></tr></tbody></table></div><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SET&gt;&gt;Device_to_switch&gt;&gt;Lampe\nSET&gt;&gt;comand_cmd1&gt;&gt;on\nSET&gt;&gt;comand_cmd2&gt;&gt;off\nSET&gt;&gt;delay_cmd2&gt;&gt;00:00:10\nSET&gt;&gt;condition_cmd1&gt;&gt;[Helligkeit:state] &lt; 100\nSET&gt;&gt;ID&gt;&gt;2\nSET&gt;&gt;PRIORITY&gt;&gt;1</code></pre></div><p>CMD1 schaltet die Lampe nur, wenn der Helligkeitswert unter 100 liegt. CMD2 erhält eine Verzögerung von zehn Sekunden. Das Ausblenden in der Oberfläche ist keine Deaktivierung. Standardmäßig sind Befehle no_action, Verzögerungen 00:00:00, Priorität 1 und ID 0. Für Expertenfelder ist MSwitch_Expert empfehlenswert. Bei Wiederholungen und verzögerten Aktionen gelten die normalen Einstellungen des Moduls.</p><p>Für ein normales Aktionsgerät besteht der Befehlswert aus dem Set-Unterbefehl und optionalen Argumenten, <strong>ohne</strong> das Wort set und ohne Gerätenamen. Bei FreeCmd muss der vollständige FHEM-Befehl eingetragen werden.</p><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SET&gt;&gt;Device_to_switch&gt;&gt;FreeCmd\nSET&gt;&gt;comand_cmd1&gt;&gt;set Lampe on\nSET&gt;&gt;comand_cmd2&gt;&gt;set Lampe off</code></pre></div><p>FreeCmd erlaubt auch FHEM-Befehlsketten und Perl-Blöcke. Der Wizard speichert sie als spätere Aktionen. Sie werden nicht an dieser Stelle direkt ausgeführt. Verwende nur Befehle, deren Wirkung du kennst. Bei einem normalen Gerät ist no_action der Standard für nicht verwendete Kanäle. Für einen FreeCmd-Zweig lässt du einen unbenutzten Kanal einfach ungesetzt.</p><h3>Gerätegruppen</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>VARDEVICES&gt;&gt;$TPL_LAMPEN&gt;&gt;Bitte die Lampen der Gruppe auswaehlen.\nMSwitch_Device_Groups&gt;&gt;LAMPENGRUPPE-&gt;$TPL_LAMPEN#[nl]\nSET&gt;&gt;Device_to_switch&gt;&gt;LAMPENGRUPPE\nSET&gt;&gt;comand_cmd1&gt;&gt;on\nSET&gt;&gt;comand_cmd2&gt;&gt;off</code></pre></div><p>MSwitch_Device_Groups ist eine eigene Anweisung ohne einleitendes SET oder ATTR. Ein Gruppenname wird durch -&gt; von der kommaseparierten Geräteliste getrennt. Mehrere Definitionen werden durch #[nl] getrennt. Das Modul unterstützt auch reguläre Ausdrücke für Gruppenmitglieder. Der Wizard ruft groupreload live auf und ergänzt die Auswahl um die Gruppen und ihre gemeinsamen Befehle; zusätzlich speichert er das Attribut MSwitch_Device_Groups in der erzeugten Konfiguration. Die Gruppe darf nur Geräte enthalten, die den beabsichtigten Befehl beherrschen. Ein einfaches ATTR&gt;&gt;SET allein aktualisiert nicht diese aktuelle Auswahl des Wizards.</p></section><section class=\"chapter\" id=\"kapitel-7\"><h2>Attribute und Readings</h2><p>Attribute werden über ATTR mit nachfolgender Methode gesetzt. Verwende die Namen und Werte, die die jeweilige FHEM-/MSwitch-Version tatsächlich unterstützt.</p><div class=\"table-wrap\"><table><thead><tr><th>Form</th><th>Wirkung</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th><code>ATTR&gt;&gt;SET&gt;&gt;Attribut&gt;&gt;Wert</code></th><th>Festen Attributwert setzen</th></tr></thead><tbody><tr><td><code>ATTR&gt;&gt;OPT&gt;&gt;Attribut&gt;&gt;Werte{Beschriftungen}&gt;&gt;Frage</code></td><td>Festgelegte Auswahl</td></tr><tr><td><code>ATTR&gt;&gt;SELECT&gt;&gt;Attribut&gt;&gt;Frage</code></td><td>Auswahl aus bekannten Attributoptionen</td></tr></tbody></table></div><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>ATTR&gt;&gt;SET&gt;&gt;MSwitch_Mode&gt;&gt;Notify\nATTR&gt;&gt;SET&gt;&gt;MSwitch_Expert&gt;&gt;1\nATTR&gt;&gt;ASK&gt;&gt;room&gt;&gt;In welchem Raum soll das MSwitch erscheinen?\nATTR&gt;&gt;OPT&gt;&gt;MSwitch_Help&gt;&gt;0,1{Aus,Ein}&gt;&gt;Hilfebuttons anzeigen?\nATTR&gt;&gt;SELECT&gt;&gt;MSwitch_Mode&gt;&gt;Welche Betriebsart?\nSET&gt;&gt;READING&gt;&gt;grenzwert&gt;&gt;25</code></pre></div><p>Bei ATTR&gt;&gt;SELECT muss das Attribut eine bekannte Werteliste besitzen; bei freien Attributen verwende ATTR&gt;&gt;ASK. ATTR&gt;&gt;SET mit leerem Wert ist nicht als zuverlässige Löschanweisung implementiert. Setze jedes Attribut möglichst nur einmal und nutze Verzweigungen für alternative Werte. Der Wizard erstellt Konfigurationszeilen, validiert aber nicht alle Attribute schon bei der Eingabe. Veraltete oder ungültige Attribute können beim Import fehlschlagen. ATTR&gt;&gt;EVENT ist wegen des Callbacks (Attributkennzeichen geht verloren) nicht empfehlenswert.</p><p>SET&gt;&gt;READING benötigt stets zwei zusätzliche Angaben, den Readingnamen und den Wert. Andere Eingabemethoden liefern nur einen Wert; verwende zunächst VARASK, wenn der Inhalt frei eingegeben werden soll.</p><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>VARASK&gt;&gt;$TPL_NAME&gt;&gt;Name des Readings?\nVARASK&gt;&gt;$TPL_WERT&gt;&gt;Wert?\nSET&gt;&gt;READING&gt;&gt;$TPL_NAME&gt;&gt;$TPL_WERT</code></pre></div><p>Fortgeschrittene Vorlagen verwenden teilweise interne Readings, etwa .Distributor. Diese sind von der Datenstruktur abhängig. Sie gehören nicht zum stabilen Sprachvokabular. Erfasse für solche Spezialkonfigurationen ein korrektes Testgerät über MSwitch-Export und vergleiche die Struktur, statt interne Trennzeichen zu erraten. Attributfunktionen und MSwitch-Laufzeitfunktionen sind keine eigenen Template-Befehle.</p></section><section class=\"chapter\" id=\"kapitel-8\"><h2>Verzweigungen, Wiederholungen und Dialoge</h2><h3>TEXT, INFO, MINIMAL, DEBUG, EXIT</h3><div class=\"table-wrap\"><table><thead><tr><th>Anweisung</th><th>Funktion</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th><code>TEXT&gt;&gt;Erklärung</code></th><th>Zeigt einen Zwischenschritt mit Weiter-Schaltfläche</th></tr></thead><tbody><tr><td><code>MINIMAL&gt;&gt;6.3</code></td><td>Mindestversion der Datenstruktur, nicht Modulversion; hält bei älterer Struktur an</td></tr><tr><td><code>DEBUG&gt;&gt;on</code> / <code>DEBUG&gt;&gt;off</code></td><td>Zeigt/versteckt interne Speicherbänke und Rohkonfiguration</td></tr><tr><td><code>EXIT</code></td><td>Beendet die Verarbeitung und führt zum gewöhnlichen Abschluss/Import der bisher aufgebauten Konfiguration</td></tr></tbody></table></div><p>TEXT und INFO dürfen einfache HTML-Formatierung wie <code>&lt;b&gt;Überschrift&lt;/b&gt;</code> und <code>&lt;br&gt;</code> enthalten. Benutze diese sparsam. EXIT ist <strong>kein Abbrechen ohne Speicherung</strong>. Bei einer direkt geladenen Vorlage kann es die Übernahme auslösen. Verwende zum Abbrechen die Oberfläche statt EXIT.</p><h3>INQ – Entscheidung mit zwei Antworten</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>INQ&gt;&gt;TPL_MIT_DELAY&gt;&gt;TPL_OHNE_DELAY&gt;&gt;Ja,Nein&gt;&gt;Soll CMD2 verzoegert werden?\nTPL_MIT_DELAY&gt;&gt;SET&gt;&gt;delay_cmd2&gt;&gt;00:00:10\nTPL_OHNE_DELAY&gt;&gt;SET&gt;&gt;delay_cmd2&gt;&gt;00:00:00</code></pre></div><p>INQ zeigt genau zwei Optionen. Hinter INQ stehen zwei frei gewählte Kennzeichen, dann die zwei Beschriftungen, anschließend die Frage. Der gewählte Bezeichner wird intern auf 1 gesetzt. Jede nachfolgende Zeile mit diesem Kennzeichen als Präfix wird ausgeführt; die andere wird übersprungen. Kennzeichen beginnen nicht mit $ und sollten eindeutig sein, ohne Leerzeichen und ohne Übereinstimmung mit einem Sprachbefehl. Die Zeilen brauchen kein Abschlusszeichen. Das Präfix gilt nur für die entsprechende einzelne Zeile.</p><h3>INCSELECT – Auswahl aus mehr als zwei Alternativen</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>INCSELECT&gt;&gt;TPL_KURZ,TPL_MITTEL,TPL_LANG&gt;&gt;5 Sekunden,30 Sekunden,1 Minute&gt;&gt;Wie lange warten?\nTPL_KURZ&gt;&gt;SET&gt;&gt;delay_cmd2&gt;&gt;00:00:05\nTPL_MITTEL&gt;&gt;SET&gt;&gt;delay_cmd2&gt;&gt;00:00:30\nTPL_LANG&gt;&gt;SET&gt;&gt;delay_cmd2&gt;&gt;00:01:00</code></pre></div><p>Die tatsächliche Schreibweise ist INCSELECT, nicht INQSELECT. Die erste Liste enthält die internen Kennzeichen, die zweite die sichtbaren Beschriftungen. Beide müssen gleich lang sein. Anders als die anderen Dialogtexte wird die Frage hier derzeit nicht durch die Variablenersetzung verarbeitet. Flags bleiben für die Dauer des Durchlaufs gesetzt. Vermeide die Wiederverwendung derselben Flags in Schleifen oder in späteren eigenständigen Entscheidungen.</p><h3>IF – programmatische Bedingung</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>VARSET&gt;&gt;$TPL_COUNT&gt;&gt;2\nIF&gt;&gt;$TPL_COUNT &gt;= 2&gt;&gt;SET&gt;&gt;READING&gt;&gt;ergebnis&gt;&gt;mehrere\nIF&gt;&gt;$TPL_COUNT &lt; 2&gt;&gt;SET&gt;&gt;READING&gt;&gt;ergebnis&gt;&gt;einzeln</code></pre></div><p>Hinter IF steht eine JavaScript-Bedingung, danach die Anweisung, die bei wahrem Ergebnis ausgeführt wird. Die Variablen werden vor der Prüfung als Text eingesetzt. Es gibt keinen eigenständigen ELSE-Befehl, keine geschweiften Blockklammern und kein ENDIF. Verwende für mehrere Aktionen mehrere IF-Zeilen bzw. einen eindeutigen Sprung.</p><div class=\"table-wrap\"><table><thead><tr><th>Ausdruck</th><th>Bedeutung</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>== / !=</th><th>Gleich / ungleich</th></tr></thead><tbody><tr><td>&lt; / &lt;= / &gt; / &gt;=</td><td>Zahlenvergleich</td></tr><tr><td>&amp;&amp; / zwei senkrechte Striche (&#124;&#124;)</td><td>Logisches UND / ODER</td></tr><tr><td>!</td><td>Verneinung</td></tr><tr><td>( )</td><td>Zusammenfassen von Teilbedingungen</td></tr></tbody></table></div><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>VARASK&gt;&gt;$TPL_MODE&gt;&gt;Bitte on oder off eingeben.\nIF&gt;&gt;&quot;$TPL_MODE&quot; == &quot;on&quot;&gt;&gt;SET&gt;&gt;READING&gt;&gt;auswahl&gt;&gt;on\nIF&gt;&gt;&quot;$TPL_MODE&quot; == &quot;off&quot;&gt;&gt;SET&gt;&gt;READING&gt;&gt;auswahl&gt;&gt;off</code></pre></div><p>Zeichenketten müssen nach der Ersetzung gültig in Anführungszeichen stehen. Diese Beispiele sind für einfache kontrollierte Werte gedacht. Bei freien Eingaben mit Anführungszeichen, Backslashes oder JavaScript-Ausdrücken kann die Auswertung fehlschlagen oder unbeabsichtigten Code ausführen. Für Endnutzer-Auswahlentscheidungen sind INQ/INCSELECT vorzuziehen. IF ist eine Bedingung der Template-Erstellung; ein späterer Readingwert gehört stattdessen in Trigger_condition oder condition_cmd1/2.</p><h3>GOTO – Sprung zu einer Marke</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>VARSET&gt;&gt;$TPL_COUNT&gt;&gt;0\n#LOOP\nVARINC&gt;&gt;$TPL_COUNT\nTEXT&gt;&gt;Durchlauf $TPL_COUNT\nIF&gt;&gt;$TPL_COUNT &lt; 3&gt;&gt;GOTO&gt;&gt;#LOOP\nSET&gt;&gt;READING&gt;&gt;durchlaeufe&gt;&gt;$TPL_COUNT</code></pre></div><p>Der Wizard sucht die Marke im vollständigen Originaltext von vorne. Die Marke muss exakt als eigenständige Zeile vorhanden sein. #LOOP ist gleichzeitig ein Kommentar. Das Beispiel zeigt drei Weiter-Dialoge und speichert danach die Zahl 3. Initialisiere Zähler vor der Marke. VARINC und VARDEC verwenden JavaScript ++ und --; nichtnumerische oder fehlende Werte führen zu NaN. Eine fehlende Sprungmarke kann den übrigen Ablauf überspringen, ein unbegrenzter Rücksprung kann den Browser blockieren. Verwende eindeutige Marken und immer eine nachweislich erreichbare Abbruchbedingung.</p><h3>REPEAT – letzten Abschnitt erneut anbieten</h3><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>SELECT&gt;&gt;Device_to_switch&gt;&gt;Welches Geraet soll zusaetzlich geschaltet werden?\nSELECT&gt;&gt;comand_cmd1&gt;&gt;Welcher Einschaltbefehl?\nREPEAT&gt;&gt;3&gt;&gt;Ein weiteres Geraet hinzufuegen?</code></pre></div><p>REPEAT zeigt Ja/Nein. Bei Ja werden die letzten N protokollierten Anweisungszeilen <strong>einschließlich der REPEAT-Zeile selbst</strong> erneut verarbeitet. Hier sind es die zwei SELECT-Anweisungen und die erneute Frage. Bei Nein geht es weiter. Der Verlauf zählt auch übersprungene Verzweigungszeilen, während Kommentare und leere Zeilen nicht gezählt werden. Verwende einfache, zusammenhängende Abschnitte und zähle exakt nach. REPEAT ist unabhängig von cmd_repeat, das erst das fertige MSwitch betrifft.</p></section><section class=\"chapter\" id=\"kapitel-9\"><h2>Sonderzeichen und Kodierung</h2><p>Normale Werte, Zeiten, einfache FHEM-Befehle und Fragen können meist direkt geschrieben werden. Bei verschachtelten Konfigurationen, mehrzeiligen Readings oder komplexem Perl-Code bietet der Wizard einen Kodier-/Dekodierbereich. Er wandelt Zeichen in folgende interne Schreibweisen um:</p><div class=\"table-wrap\"><table><thead><tr><th>Zeichen</th><th>Kodierung</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>Zeilenumbruch</th><th>#[nl]</th></tr></thead><tbody><tr><td>Semikolon ;</td><td>#[se]</td></tr><tr><td>Leerzeichen</td><td>#[sp]</td></tr><tr><td>Tabulator</td><td>#[tab]</td></tr><tr><td>Backslash</td><td>#[bs]</td></tr><tr><td>Komma ,</td><td>#[ko]</td></tr><tr><td>Senkrechter Strich (Pipe)</td><td>#[wa]</td></tr><tr><td>Apostroph</td><td>#[st]</td></tr></tbody></table></div><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code>ATTR&gt;&gt;SET&gt;&gt;MSwitch_Device_Groups&gt;&gt;Gruppe1-&gt;Lampe1,Lampe2#[nl]Gruppe2-&gt;Lampe3</code></pre></div><p>Kodierungen dürfen nicht mit dem Syntax-Trenner &gt;&gt; oder internen Strukturtrennzeichen verwechselt werden. Der eingebettete Wizard dekodiert sp, dp, se, bs, ko, wa und st vor der Hex-Übertragung; nl und tab können im Konfigurationstext verbleiben und werden nur in den jeweils unterstützten Modulbereichen weiter verarbeitet. Teste mehrzeilige Inhalte ausdrücklich. Das FreeCmd-Eingabefeld kodiert bestimmte Zeichen automatisch und behandelt Zeilenumbrüche als doppelte Semikolons. Kodierzeichen sind daher kein allgemeines Escaping für jedes Eingabefeld. Bezeichner wie #[NF], #[ND], [TRENNER] und [NEXTTIMER] dienen internen Strukturen; letztere Zeitmarke ist für die oben gezeigte Verwendung vorgesehen. Die beim Speichern der Vorlage verwendeten Transportmarker [EOL], [SE], [SP], [RA], [PL], [AN], [AND] erzeugt der Wizard selbst. Sie gehören nicht in normalen Template-Code.</p></section><section class=\"chapter\" id=\"kapitel-10\"><h2>Drei vollständige Praxisbeispiele</h2><h3>Beispiel A – Ein Sensor schaltet eine Lampe</h3><p>Ziel: Ein Sensor löst bei einem vom Anwender eingegebenen Ereignis CMD1 aus. Der Wizard lässt Sensor, Event, Zielgerät und dessen Einschaltbefehl auswählen. Es wird nur CMD1 eingerichtet.</p><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code># Universelles einfaches Notify\nMINIMAL&gt;&gt;6.3\nSET&gt;&gt;INFO&gt;&gt;Ein Sensor schaltet ein Geraet\nATTR&gt;&gt;SET&gt;&gt;MSwitch_Mode&gt;&gt;Notify\nATTR&gt;&gt;SET&gt;&gt;room&gt;&gt;MSwitch_Test\nSELECT&gt;&gt;Trigger_device&gt;&gt;Welches Geraet liefert das Event?\nPREASSIGMENT&gt;&gt;state:on\nASK&gt;&gt;MSwitch_cmd1&gt;&gt;Event ohne Geraetenamen (bei GLOBAL mit Namen).\nPREASSIGMENT&gt;&gt;\nSELECT&gt;&gt;Device_to_switch&gt;&gt;Welches Geraet soll geschaltet werden?\nSELECT&gt;&gt;comand_cmd1&gt;&gt;Welcher Befehl soll bei dem Event ausgefuehrt werden?\nTEXT&gt;&gt;Bitte kontrolliere die fertige Konfiguration.</code></pre></div><p>Wähle ein wirklich vorhandenes Testgerät als Ziel, beispielsweise einen FHEM-Dummy mit gültigem Befehl. Bei einem einzelnen Sensor, der state:on meldet, wird CMD1 durch dieses Event gestartet. Wenn du GLOBAL auswählst, muss der vollständige Ereignisausdruck den Gerätenamen enthalten; für dieses Einstiegsbeispiel ist ein einzelner Sensor sinnvoller. CMD2 bleibt unverändert no_action. Prüfe nach dem Import die Events und löse das gewünschte Ereignis einmal aus.</p><h3>Beispiel B – Full-Gerät mit Ein/Aus und optionaler Ausschaltverzögerung</h3><p>Ziel: Das neue MSwitch schaltet ein vorhandenes Ziel manuell ein und aus. Die Vorlage fragt nach einem Zielgerät und einer optionalen Verzögerung.</p><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code># Manuell schaltbare Lampe\nMINIMAL&gt;&gt;6.3\nSET&gt;&gt;INFO&gt;&gt;Ein-Aus-Schalter mit optionaler Verzoegerung\nATTR&gt;&gt;SET&gt;&gt;MSwitch_Mode&gt;&gt;Full\nATTR&gt;&gt;SET&gt;&gt;room&gt;&gt;MSwitch_Test\nATTR&gt;&gt;SET&gt;&gt;MSwitch_Expert&gt;&gt;1\nSET&gt;&gt;Trigger_device&gt;&gt;no_trigger\nSELECT&gt;&gt;Device_to_switch&gt;&gt;Lampe mit on/off-Unterstuetzung waehlen.\nSET&gt;&gt;comand_cmd1&gt;&gt;on\nSET&gt;&gt;comand_cmd2&gt;&gt;off\nINQ&gt;&gt;TPL_DIRECT&gt;&gt;TPL_DELAY&gt;&gt;Sofort,Verzoegert&gt;&gt;Wann soll ausgeschaltet werden?\nTPL_DIRECT&gt;&gt;SET&gt;&gt;delay_cmd2&gt;&gt;00:00:00\nTPL_DELAY&gt;&gt;PREASSIGMENT&gt;&gt;00:00:10\nTPL_DELAY&gt;&gt;ASK&gt;&gt;delay_cmd2&gt;&gt;Verzoegerung als HH:MM:SS eingeben.\nPREASSIGMENT&gt;&gt;\nTEXT&gt;&gt;Test: Betaetige on und off erst nach der Uebernahme.</code></pre></div><p>Die beiden Schaltkanäle gehören zum selben Aktionszweig. Die Bedingung der Auswahl wird nur beim Einrichten geprüft. Die Ausschaltverzögerung dagegen wird bei jedem späteren CMD2 angewendet. Stelle sicher, dass das Ziel tatsächlich on/off unterstützt.</p><h3>Beispiel C – Zeitgesteuerte Aktion mit eigener Uhrzeit</h3><p>Ziel: An Werktagen morgens und täglich abends ein Ziel schalten. Der Benutzer gibt die Uhrzeiten an. Die Zeitwerte werden beim Einrichten in die Timer übernommen.</p><div class=\"snippet\"><div class=\"snippet-head\"><span>Template-Code</span><button type=\"button\" class=\"copy\">Kopieren</button></div><pre><code># Wochentags einschalten, taeglich ausschalten\nMINIMAL&gt;&gt;6.3\nSET&gt;&gt;INFO&gt;&gt;Meine Schaltuhr\nATTR&gt;&gt;SET&gt;&gt;MSwitch_Mode&gt;&gt;Notify\nATTR&gt;&gt;SET&gt;&gt;room&gt;&gt;MSwitch_Test\nPREASSIGMENT&gt;&gt;07:00\nVARASK&gt;&gt;$TPL_START&gt;&gt;Einschaltzeit HH:MM (Montag bis Freitag).\nPREASSIGMENT&gt;&gt;22:00\nVARASK&gt;&gt;$TPL_STOP&gt;&gt;Ausschaltzeit HH:MM (taeglich).\nPREASSIGMENT&gt;&gt;\nSET&gt;&gt;Time_cmd1&gt;&gt;TIME=$TPL_START|WDAY=1,2,3,4,5\nSET&gt;&gt;Time_cmd2&gt;&gt;TIME=$TPL_STOP\nSELECT&gt;&gt;Device_to_switch&gt;&gt;Geraet mit on/off-Unterstuetzung waehlen.\nSET&gt;&gt;comand_cmd1&gt;&gt;on\nSET&gt;&gt;comand_cmd2&gt;&gt;off\nSET&gt;&gt;READING&gt;&gt;vorlage&gt;&gt;Schaltuhr\nTEXT&gt;&gt;Kontrolliere nach der Uebernahme die aktiven Timer.</code></pre></div><p>Die Timer werden beim Erstellen der Gerätekonfiguration gespeichert. Nachträgliche Änderungen an der ursprünglichen Vorlagendatei ändern bestehende Geräte nicht automatisch. Für eine dynamisch über ein Reading einstellbare Zeit wäre ein anderer Aufbau mit Reading und Laufzeitreferenz nötig.</p></section><section class=\"chapter\" id=\"kapitel-11\"><h2>Fehler suchen und sicher testen</h2><div class=\"table-wrap\"><table><thead><tr><th>Problem</th><th>Prüfen</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>Nichts geschieht</th><th>Schlüsselwort, Großschreibung, &gt;&gt;, keine führenden Leerzeichen; unbekannte Zeilen werden häufig einfach übersprungen</th></tr></thead><tbody><tr><td>Befehl landet im falschen Zweig</td><td>Erst Device_to_switch, dann alle Einstellungen dieses Zweigs</td></tr><tr><td>$TPL_NAME bleibt stehen</td><td>Variable korrekt geschrieben und vor Verwendung gesetzt?</td></tr><tr><td>IF meldet JavaScript-Fehler</td><td>Aufgelöster Ausdruck gültig? Zeichenketten korrekt in doppelten Anführungszeichen?</td></tr><tr><td>Beide Entscheidungsvarianten laufen</td><td>Flags erneut benutzt? INQ setzt einmal gewählte Flags nicht zurück</td></tr><tr><td>REPEAT wiederholt unerwartet viel</td><td>Anzahl einschließlich REPEAT prüfen, auch übersprungene Zeilen zählen</td></tr><tr><td>Zeit wird nicht ausgeführt</td><td>Format und Timerfilter prüfen, aktive Timer ansehen, Gerätebetriebsart beachten</td></tr><tr><td>Variable enthält falsches Event</td><td>Den tatsächlichen Monitortext und Gerätepräfix prüfen</td></tr><tr><td>Letztes Reading fehlt teilweise</td><td>Bekannte VARREADING-Einschränkung; Namen per VARASK eingeben</td></tr><tr><td>Vorlage gespeichert, Gerät unverändert</td><td>Quelltext gespeichert, nicht MSwitch-Konfiguration übernommen</td></tr><tr><td>Browser hängt</td><td>Unbegrenztes GOTO bzw. zu viele rekursive Anweisungen vermeiden, Seite neu laden</td></tr></tbody></table></div><h3>Checkliste vor Veröffentlichung</h3><ol><li>Teste in einem frischen MSwitch, niemals zuerst an einer laufenden wichtigen Automation.</li><li>Starte die Vorlage mindestens einmal für jede mögliche Verzweigung.</li><li>Kontrolliere die Rohkonfiguration mit DEBUG&gt;&gt;on und anschließend die sichtbare MSwitch-Konfiguration.</li><li>Sind alle benötigten Attribute, Readings, Trigger, Zeiten und Aktionszweige vorhanden?</li><li>Stimmen Geräte- und Readingnamen sowie Set-Befehle in der Zielinstallation?</li><li>Teste auch leere oder ungültige Benutzereingaben. Der Wizard validiert viele Werte nicht von selbst.</li><li>Verwende bei globalen Triggern eine passende Whitelist. Prüfe Wiederholungen und Verzögerungen auf unerwartete Nebenwirkungen.</li><li>Speichere die getestete Textvorlage unter einem eindeutigen Namen. Verwende am Ende DEBUG&gt;&gt;off oder entferne die Debug-Zeile.</li></ol></section><section class=\"chapter\" id=\"kapitel-12\"><h2>Sonderfälle der Version 8.0.13</h2><p>Die folgenden Bezeichnungen sind im Quellcode oder in historischen Vorlagen vorhanden, aber nicht als zuverlässig funktionierende reguläre Anweisungen zu empfehlen:</p><div class=\"table-wrap\"><table><thead><tr><th>Bezeichnung</th><th>Tatsächlicher Stand</th></tr></thead><tbody></tbody></table></div><p>|---|---|</p><div class=\"table-wrap\"><table><thead><tr><th>VARDEVICE</th><th>Einzelauswahl ist implementiert, fehlt aber in der Liste der direkt akzeptierten Anweisungen. Eine nackte VARDEVICE-Zeile wird normalerweise übersprungen. Der Pfad über IF&gt;&gt;true&gt;&gt;VARDEVICE&gt;&gt;$TPL_GERAET&gt;&gt;Frage erreicht den Handler. Vorzugsweise VARDEVICES mit Aufforderung zur Einzelauswahl verwenden.</th></tr></thead><tbody><tr><td>SET&gt;&gt;AUTOR&gt;&gt;Name</td><td>In älteren Vorlagen vorhanden, aber kein verarbeitetes SET-Ziel. Metadaten als Kommentar notieren.</td></tr><tr><td>INFO&gt;&gt;Text</td><td>Ältere Schreibweise aus Vorlagen, keine reguläre Anweisung. Richtig: SET&gt;&gt;INFO&gt;&gt;Text.</td></tr><tr><td>ATTR&gt;&gt;EVENT</td><td>Wird als Dialog erkannt, aber die Übernahme verwendet SET ohne ATTR. Nicht benutzen.</td></tr><tr><td>ATTR&gt;&gt;SET&gt;&gt;Attribut&gt;&gt;</td><td>Keine zuverlässige Löschfunktion.</td></tr><tr><td>VARREADING</td><td>Aufbereitung kann das letzte Zeichen der Readingliste entfernen; prüfen oder VARASK nutzen.</td></tr><tr><td>Wiederholter Start</td><td>Variablen, PREASSIGMENT und andere interne Speicher werden nicht vollständig zurückgesetzt. Zum reproduzierbaren Testen die Wizard-Seite neu öffnen.</td></tr><tr><td>Unbekannte Anweisungen</td><td>Keine umfassende Syntaxvalidierung, keine garantierte Fehlermeldung.</td></tr><tr><td>Sonderzeichen</td><td>Übergabe und Hexkodierung sind für beliebige Unicode-Zeichen nicht abgesichert. Für technische Namen ASCII bevorzugen, komplexe Inhalte testen.</td></tr></tbody></table></div><p>Diese Hinweise beschreiben den vorhandenen Interpreter, nicht eine künftig geplante Erweiterung. Die Hilfe dokumentiert alle erkannten Hauptanweisungen sowie alle SET-Ziele der Version 8.0.13; ihr Schwerpunkt ist die Template-Sprache, nicht die vollständige MSwitch-Commandref.</p><h3>Quellbasis</h3><p>Ausgewertet wurden MSwitch_Wizard.js (8.0.13, insbesondere starttemplate, testline, execcmd, die Abfrage-Callbacks, changevar und makedevice), die moderne Einbettung des Wizards sowie Timer-, Gruppen-, Reading- und Template-Funktionen in 98_MSwitch.pm und die deutsche Modulhilfe. Zusätzlich wurden 13 bestehende Vorlagen aus Byte009/MSwitch_Templates zum Abgleich herangezogen, darunter einfaches_Notify, allround_Notify, Schaltuhr, Beleuchtungsautomatik, Rolloautomatik und TintFB_Hue_Bridge. Die Beispiele in dieser Anleitung sind eigenständige, vereinfachte Lernvorlagen. Das Dummy-Beispiel, die drei Praxisbeispiele und die IF-/GOTO-Beispiele wurden mit dem originalen JavaScript-Interpreter und simulierten Dialogantworten auf ihre erzeugten Konfigurationsfelder geprüft. Auch der VARDEVICE-Sonderpfad wurde so geprüft. Eine Live-Ausführung auf dem Raspberry Pi erfolgte bewusst nicht. Die vollständige Ausführung in einer realen FHEM-Installation hängt von den dort vorhandenen Geräten, Ereignissen und Attributen ab.</p></section><div class=\"th-empty\" hidden>Keine passenden Kapitel gefunden.</div></div></div><p class=\"th-footer\">Beispiele kannst du kopieren und selbst in den Template-Editor einfügen. Beim Lesen wird keine Konfiguration geändert.</p>";
    const sizes=document.createElement('style');sizes.textContent=":is(button,input[type=button],input[type=submit],input[type=reset]){box-sizing:border-box!important;min-height:44px!important;height:auto!important;max-width:100%!important;\n font-family:system-ui,sans-serif!important;font-weight:500!important;font-size:14px!important;font-style:normal!important;\n line-height:1.25!important;letter-spacing:normal!important;white-space:normal!important;overflow-wrap:break-word!important;\n padding:6px 9px!important;text-align:center!important;align-items:center!important;justify-content:center!important}\n@media(max-width:720px),(pointer:coarse){:is(button,input[type=button],input[type=submit],input[type=reset]){padding:5px 6px!important}}\n:is(.tools,.bar,.flex,.rail,.th-nav,div[style*=\"flex\"]):has(>button+button){align-items:stretch!important;flex-wrap:wrap}\n:is(.tools,.bar,.flex,.rail,.th-nav,div[style*=\"flex\"])>button{align-self:stretch!important;min-width:0;flex:1 1 132px}\n";shadow.append(sizes);
    const search=shadow.querySelector('#th-search'), status=shadow.querySelector('#th-status');
    const scroller=shadow.querySelector('.th-scroll'), noResult=shadow.querySelector('.th-empty');
    const chapters=[...shadow.querySelectorAll('.chapter')];
    const nav=[...shadow.querySelectorAll('[data-chapter]')];
    let lastFocus=null, current=0;
    function selectChapter(index){
        if(!chapters[index]||nav[index].hidden)return;
        current=index;
        chapters.forEach((s,i)=>s.hidden=i!==index);
        nav.forEach((n,i)=>{n.classList.toggle('active',i===index);if(i===index)n.setAttribute('aria-current','true');else n.removeAttribute('aria-current');});
        noResult.hidden=true;scroller.scrollTop=0;
    }
    function filter(){
        const words=search.value.toLocaleLowerCase('de').trim().split(/\s+/).filter(Boolean);
        const matches=chapters.map(s=>words.every(w=>s.textContent.toLocaleLowerCase('de').includes(w)));
        nav.forEach((b,i)=>b.hidden=!matches[i]);
        status.textContent=words.length?matches.filter(Boolean).length+' passende Kapitel':'';
        if(!matches.some(Boolean)){chapters.forEach(s=>s.hidden=true);noResult.hidden=false;return;}
        selectChapter(matches[current]?current:matches.indexOf(true));
    }
    function setOpen(open,trigger){
        if(open){lastFocus=trigger||helpButton;host.hidden=false;helpButton.setAttribute('aria-expanded','true');helpButton.textContent='✕  Hilfe schließen';requestAnimationFrame(()=>{host.scrollIntoView({block:'nearest'});search.focus({preventScroll:true});});}
        else {host.hidden=true;helpButton.setAttribute('aria-expanded','false');helpButton.textContent='ⓘ  Template-Hilfe';if(lastFocus&&lastFocus.isConnected&&lastFocus.offsetParent!==null)lastFocus.focus({preventScroll:true});else helpButton.focus({preventScroll:true});}
    }
    shadow.querySelector('#th-close').addEventListener('click',()=>setOpen(false));
    search.addEventListener('input',filter);
    nav.forEach((b,i)=>b.addEventListener('click',()=>selectChapter(i)));
    // Copy only; never execute or overwrite the user's current template.
    shadow.querySelectorAll('.copy').forEach(b=>b.addEventListener('click',async()=>{
        const code=b.closest('.snippet').querySelector('pre').textContent;
        try{
            if(navigator.clipboard&&window.isSecureContext)await navigator.clipboard.writeText(code);
            else {const temp=make('textarea');temp.value=code;temp.style.cssText='position:fixed;opacity:0';shadow.appendChild(temp);temp.select();const ok=document.execCommand('copy');temp.remove();if(!ok)throw Error('copy');}
            b.textContent='Kopiert ✓';
        }catch(e){const range=document.createRange();range.selectNodeContents(b.closest('.snippet').querySelector('pre'));const selection=typeof shadow.getSelection==='function'?shadow.getSelection():window.getSelection();selection.removeAllRanges();selection.addRange(range);b.textContent='Markiert – Strg+C';}
        setTimeout(()=>{b.textContent='Kopieren';},2000);
    }));
    selectChapter(0);
    return setOpen;
    }

    // Reorganize the editor's existing controls without touching values or handlers.
    const nameField=document.getElementById('templatename'), save=document.getElementById('savetemplata'), decodePanel=document.getElementById('decode'),
        textarea=document.getElementById('emptyarea'), execute=document.getElementById('execbutton');
    const oldHelp=editor.querySelector('input[value="Hilfe"]'), codec=editor.querySelector('input[value="FreeCmd kodieren"]');
    if(nameField&&save&&decodePanel&&textarea&&execute&&oldHelp&&codec){
        const header=make('div','msw-template-editor-header'), nameBox=make('div','msw-template-name'), nameLabel=make('label','msw-template-label','Vorlagenname');
        nameLabel.htmlFor=nameField.id;nameField.placeholder='Meine_Vorlage';nameBox.append(nameLabel,nameField);
        const actions=make('div','msw-template-editor-actions');
        oldHelp.removeAttribute('onclick');oldHelp.onclick=()=>setOpen(true,oldHelp);oldHelp.value='Template-Hilfe';
        codec.value='FreeCmd kodieren';save.value='Lokal speichern';actions.append(codec,save,oldHelp);header.append(nameBox,actions);
        const codeLabel=make('label','msw-template-label','Template-Quelltext');codeLabel.htmlFor=textarea.id;
        textarea.spellcheck=false;textarea.setAttribute('autocapitalize','off');textarea.setAttribute('autocomplete','off');
        const footer=make('div','msw-template-editor-footer');footer.append(execute);
        editor.replaceChildren(header,decodePanel,codeLabel,textarea,footer);
        editor.classList.add('msw-template-editor');
    }
}

function MSwitch_WizardWrite(op,value){
    if(window.MSwitch_KeepNotify && op==='notifyset' && value==='no_trigger')return;
    if(!window.MSwitch_AjaxWrite){alert('MSwitch JS/Perl - Ctrl+F5');return;}
    window.MSwitch_AjaxWrite('set '+devicename+' '+op+' '+String(value||'').replace(/;/g,';;'),op).catch(()=>{});
}

// Tatsächliche Skriptauswertung auf dieser Browserseite; kein Nachladen für Dateistatus.
if(typeof window!=="undefined"){
    window.MSwitch_LoadedAssets=window.MSwitch_LoadedAssets||Object.create(null);
    window.MSwitch_LoadedAssets['MSwitch_Wizard.js']=Date.now();
}
